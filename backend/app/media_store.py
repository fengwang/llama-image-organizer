from __future__ import annotations

import json
import logging
import sqlite3
import threading
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Optional

from .config import Settings
from .thumbnail import ThumbnailService


logger = logging.getLogger(__name__)


@dataclass
class ImageRecord:
    album_id: str
    image_id: str
    file_name: str
    ext: str
    caption: str | None
    description: str | None
    size_bytes: int
    width: int | None
    height: int | None
    mtime: float
    path: Path


class MediaStore:
    def __init__(self, settings: Settings, thumbnail_service: ThumbnailService) -> None:
        self.settings = settings
        self.thumbnail_service = thumbnail_service
        self.db_path = self.settings.cache_dir / "media_index.db"
        self.thumbnail_root = self.settings.cache_dir / self.settings.thumbnail_dir_name
        self._conn = sqlite3.connect(self.db_path, check_same_thread=False)
        self._conn.row_factory = sqlite3.Row
        self._lock = threading.Lock()
        self._initialize_schema()

    def _initialize_schema(self) -> None:
        with self._lock:
            self._conn.execute("PRAGMA foreign_keys = ON;")
            self._conn.execute("PRAGMA journal_mode = WAL;")
            self._conn.execute("PRAGMA synchronous = NORMAL;")
            self._conn.executescript(
                """
                CREATE TABLE IF NOT EXISTS albums (
                    id TEXT PRIMARY KEY,
                    title TEXT NOT NULL,
                    path TEXT NOT NULL,
                    image_count INTEGER NOT NULL DEFAULT 0,
                    cover_image_id TEXT,
                    updated_at REAL NOT NULL
                );

                CREATE TABLE IF NOT EXISTS images (
                    album_id TEXT NOT NULL,
                    id TEXT NOT NULL,
                    file_name TEXT NOT NULL,
                    ext TEXT NOT NULL,
                    path TEXT NOT NULL,
                    size_bytes INTEGER NOT NULL,
                    width INTEGER,
                    height INTEGER,
                    caption TEXT,
                    description TEXT,
                    mtime REAL NOT NULL,
                    created_at REAL NOT NULL,
                    updated_at REAL NOT NULL,
                    PRIMARY KEY (album_id, id),
                    FOREIGN KEY (album_id) REFERENCES albums(id) ON DELETE CASCADE
                );

                CREATE INDEX IF NOT EXISTS idx_images_caption ON images(caption);
                CREATE INDEX IF NOT EXISTS idx_images_description ON images(description);
                CREATE INDEX IF NOT EXISTS idx_images_album ON images(album_id);
                """
            )
            self._conn.commit()

    def close(self) -> None:
        with self._lock:
            self._conn.close()

    def rebuild_index(self) -> dict[str, int]:
        """Scan dataset directory and update sqlite index."""
        dataset_root = self.settings.dataset_root
        if not dataset_root.exists() or not dataset_root.is_dir():
            raise FileNotFoundError(f"Dataset directory not found: {dataset_root}")

        start_time = time.time()
        logger.info("Starting dataset scan in %s", dataset_root)

        # Ensure cache directories exist.
        self.settings.cache_dir.mkdir(parents=True, exist_ok=True)
        self.thumbnail_root.mkdir(parents=True, exist_ok=True)

        with self._lock:
            existing_images = {
                (row["album_id"], row["id"]): (row["mtime"], row["size_bytes"])
                for row in self._conn.execute(
                    "SELECT album_id, id, mtime, size_bytes FROM images"
                )
            }
            existing_albums = {
                row["id"] for row in self._conn.execute("SELECT id FROM albums")
            }

        found_images: set[tuple[str, str]] = set()
        found_albums: set[str] = set()
        album_stats: dict[str, dict[str, Optional[str] | int]] = {}

        allowed_extensions = set(
            ext.lower() for ext in self.settings.allowed_extensions
        )

        album_dirs = sorted(
            (path for path in dataset_root.rglob("*") if path.is_dir()),
            key=lambda path: path.relative_to(dataset_root).as_posix(),
        )

        for album_dir in album_dirs:
            album_rel = album_dir.relative_to(dataset_root)
            if album_rel == Path("."):
                continue
            album_id = album_rel.as_posix()
            found_albums.add(album_id)
            title = self._make_album_title(album_rel)
            now = time.time()
            self._upsert_album(album_id, title, album_dir, now)

            album_stats.setdefault(album_id, {"count": 0, "cover": None})

            image_files = sorted(
                (
                    p
                    for p in album_dir.iterdir()
                    if p.is_file() and p.suffix[1:].lower() in allowed_extensions
                ),
                key=lambda p: p.name,
            )

            for image_path in image_files:
                image_id = image_path.stem
                json_path = album_dir / f"{image_id}.json"
                if not json_path.exists():
                    logger.warning("Metadata JSON missing for %s", image_path)
                    continue

                stat = image_path.stat()
                key = (album_id, image_id)
                needs_update = key not in existing_images or existing_images[key] != (
                    stat.st_mtime,
                    stat.st_size,
                )

                caption: str | None = None
                description: str | None = None

                if needs_update:
                    try:
                        with json_path.open("r", encoding="utf-8") as fp:
                            metadata = json.load(fp)
                        caption = metadata.get("caption")
                        description = metadata.get("description")
                    except json.JSONDecodeError:
                        logger.exception("Invalid JSON metadata for %s", json_path)
                        continue

                    width, height = self._read_image_dimensions(image_path)
                    record = ImageRecord(
                        album_id=album_id,
                        image_id=image_id,
                        file_name=image_path.name,
                        ext=image_path.suffix[1:].lower(),
                        caption=caption,
                        description=description,
                        size_bytes=stat.st_size,
                        width=width,
                        height=height,
                        mtime=stat.st_mtime,
                        path=image_path,
                    )
                    self._upsert_image(record, now)
                else:
                    caption = None
                    description = None
                    # keep existing metadata; no DB touch needed

                found_images.add(key)

                stats = album_stats[album_id]
                stats["count"] = int(stats.get("count", 0)) + 1
                if stats.get("cover") is None:
                    stats["cover"] = image_id

                thumb_path = self.thumbnail_root / album_id / f"{image_id}.jpg"
                if (
                    not thumb_path.exists()
                    or thumb_path.stat().st_mtime < stat.st_mtime
                ):
                    self.thumbnail_service.schedule(
                        image_path, thumb_path, self.settings.thumbnail_size
                    )

        removed_images = set(existing_images.keys()) - found_images
        removed_albums = existing_albums - found_albums

        with self._lock:
            if removed_images:
                self._conn.executemany(
                    "DELETE FROM images WHERE album_id = ? AND id = ?",
                    removed_images,
                )
            if removed_albums:
                self._conn.executemany(
                    "DELETE FROM albums WHERE id = ?",
                    ((album_id,) for album_id in removed_albums),
                )

            for album_id, stats in album_stats.items():
                self._conn.execute(
                    "UPDATE albums SET image_count = ?, cover_image_id = ?, updated_at = ? WHERE id = ?",
                    (stats.get("count", 0), stats.get("cover"), time.time(), album_id),
                )

            self._conn.commit()

        duration = time.time() - start_time
        logger.info(
            "Dataset scan completed in %.2fs. Albums: %d, Images: %d, Removed images: %d",
            duration,
            len(found_albums),
            len(found_images),
            len(removed_images),
        )

        return {
            "albums": len(found_albums),
            "images": len(found_images),
            "removed_images": len(removed_images),
            "duration_seconds": duration,
        }

    def list_albums(self) -> list[sqlite3.Row]:
        with self._lock:
            cursor = self._conn.execute(
                """
                SELECT
                    id,
                    title,
                    image_count,
                    cover_image_id,
                    updated_at
                FROM albums
                ORDER BY title COLLATE NOCASE
                """
            )
            return cursor.fetchall()

    def get_album(self, album_id: str) -> Optional[sqlite3.Row]:
        with self._lock:
            cursor = self._conn.execute(
                """
                SELECT
                    id,
                    title,
                    image_count,
                    cover_image_id,
                    updated_at
                FROM albums
                WHERE id = ?
                """,
                (album_id,),
            )
            return cursor.fetchone()

    def list_album_images(
        self, album_id: str, offset: int, limit: int
    ) -> list[sqlite3.Row]:
        with self._lock:
            cursor = self._conn.execute(
                """
                SELECT
                    album_id,
                    id,
                    file_name,
                    ext,
                    size_bytes,
                    width,
                    height,
                    caption,
                    description,
                    mtime
                FROM images
                WHERE album_id = ?
                ORDER BY id
                LIMIT ? OFFSET ?
                """,
                (album_id, limit, offset),
            )
            return cursor.fetchall()

    def count_album_images(self, album_id: str) -> int:
        with self._lock:
            cursor = self._conn.execute(
                "SELECT COUNT(*) AS cnt FROM images WHERE album_id = ?", (album_id,)
            )
            row = cursor.fetchone()
            return int(row["cnt"]) if row else 0

    def get_image(self, album_id: str, image_id: str) -> Optional[sqlite3.Row]:
        with self._lock:
            cursor = self._conn.execute(
                """
                SELECT
                    album_id,
                    id,
                    file_name,
                    ext,
                    size_bytes,
                    width,
                    height,
                    caption,
                    description,
                    mtime
                FROM images
                WHERE album_id = ? AND id = ?
                """,
                (album_id, image_id),
            )
            return cursor.fetchone()

    def search_images(
        self, query: str, limit: int, offset: int
    ) -> tuple[list[sqlite3.Row], int]:
        pattern = f"%{query}%"
        with self._lock:
            total_cursor = self._conn.execute(
                """
                SELECT COUNT(*) AS cnt
                FROM images
                WHERE caption LIKE ? OR description LIKE ?
                """,
                (pattern, pattern),
            )
            total_row = total_cursor.fetchone()
            total = int(total_row["cnt"]) if total_row else 0

            cursor = self._conn.execute(
                """
                SELECT
                    album_id,
                    id,
                    file_name,
                    caption,
                    description,
                    size_bytes,
                    width,
                    height,
                    mtime
                FROM images
                WHERE caption LIKE ? OR description LIKE ?
                ORDER BY album_id, id
                LIMIT ? OFFSET ?
                """,
                (pattern, pattern, limit, offset),
            )
            return cursor.fetchall(), total

    def get_album_path(self, album_id: str) -> Path:
        with self._lock:
            cursor = self._conn.execute(
                "SELECT path FROM albums WHERE id = ?",
                (album_id,),
            )
            row = cursor.fetchone()

        if row:
            album_path = Path(row["path"])
            if album_path.exists():
                return album_path
            logger.debug(
                "Stored album path missing on disk: %s for %s", album_path, album_id
            )

        fallback = (self.settings.dataset_root / album_id).resolve()
        logger.debug("Falling back to derived album path %s for %s", fallback, album_id)
        return fallback

    def get_image_path(
        self, album_id: str, image_id: str, ext: str | None = None
    ) -> Path:
        if ext:
            album_path = self.get_album_path(album_id)
            return album_path / f"{image_id}.{ext}"

        with self._lock:
            cursor = self._conn.execute(
                "SELECT file_name, path FROM images WHERE album_id = ? AND id = ?",
                (album_id, image_id),
            )
            row = cursor.fetchone()
            if not row:
                raise FileNotFoundError(f"Image not indexed: {album_id}/{image_id}")
            image_path_str = row["path"]
            if image_path_str:
                image_path = Path(image_path_str)
                if image_path.exists():
                    return image_path
                logger.debug(
                    "Indexed image path missing on disk: %s for %s/%s",
                    image_path,
                    album_id,
                    image_id,
                )
            file_name = row["file_name"]

        album_path = self.get_album_path(album_id)
        fallback = album_path / file_name
        logger.debug(
            "Falling back to derived image path %s for %s/%s",
            fallback,
            album_id,
            image_id,
        )
        return album_path / file_name

    def get_thumbnail_path(self, album_id: str, image_id: str) -> Path:
        return self.thumbnail_root / album_id / f"{image_id}.jpg"

    def _upsert_album(
        self, album_id: str, title: str, path: Path, timestamp: float
    ) -> None:
        with self._lock:
            self._conn.execute(
                """
                INSERT INTO albums (id, title, path, updated_at)
                VALUES (?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    title = excluded.title,
                    path = excluded.path,
                    updated_at = excluded.updated_at
                """,
                (album_id, title, str(path), timestamp),
            )

    def _upsert_image(self, record: ImageRecord, timestamp: float) -> None:
        with self._lock:
            self._conn.execute(
                """
                INSERT INTO images (
                    album_id,
                    id,
                    file_name,
                    ext,
                    path,
                    size_bytes,
                    width,
                    height,
                    caption,
                    description,
                    mtime,
                    created_at,
                    updated_at
                )
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(album_id, id) DO UPDATE SET
                    file_name = excluded.file_name,
                    ext = excluded.ext,
                    path = excluded.path,
                    size_bytes = excluded.size_bytes,
                    width = excluded.width,
                    height = excluded.height,
                    caption = excluded.caption,
                    description = excluded.description,
                    mtime = excluded.mtime,
                    updated_at = excluded.updated_at
                """,
                (
                    record.album_id,
                    record.image_id,
                    record.file_name,
                    record.ext,
                    str(record.path),
                    record.size_bytes,
                    record.width,
                    record.height,
                    record.caption,
                    record.description,
                    record.mtime,
                    timestamp,
                    timestamp,
                ),
            )

    @staticmethod
    def _make_album_title(rel_path: Path) -> str:
        parts = [
            segment.replace("_", " ").title()
            for segment in rel_path.parts
            if segment and segment != "."
        ]
        return " / ".join(parts) if parts else rel_path.as_posix()

    @staticmethod
    def _read_image_dimensions(image_path: Path) -> tuple[int, int]:
        from PIL import Image

        with Image.open(image_path) as img:
            return img.width, img.height
