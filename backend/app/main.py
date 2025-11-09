from __future__ import annotations

import asyncio
import contextlib
import logging
from datetime import datetime
from pathlib import Path
from typing import Optional

from fastapi import FastAPI, HTTPException, Query, Request, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse

from .config import Settings, load_settings
from .media_store import MediaStore
from .schemas import AlbumSummary, ImageItem, PaginatedImages, SearchResponse
from .thumbnail import ThumbnailService

logger = logging.getLogger("image_organizer")
logging.basicConfig(level=logging.INFO)

settings = load_settings()
thumbnail_service = ThumbnailService(workers=4)
media_store = MediaStore(settings, thumbnail_service)


def create_app() -> FastAPI:
    app = FastAPI(title="Image Organizer", version="1.0.0")

    app.add_middleware(
        CORSMiddleware,
        allow_origins=["*"],
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    @app.on_event("startup")
    async def startup_event() -> None:
        thumbnail_service.start()
        await asyncio.to_thread(media_store.rebuild_index)
        app.state.rescan_task = asyncio.create_task(_periodic_rescan())

    @app.on_event("shutdown")
    async def shutdown_event() -> None:
        rescan_task: Optional[asyncio.Task] = getattr(app.state, "rescan_task", None)
        if rescan_task:
            rescan_task.cancel()
            with contextlib.suppress(asyncio.CancelledError):
                await rescan_task
        thumbnail_service.stop()
        media_store.close()

    @app.get("/health")
    async def health() -> dict[str, str]:
        return {"status": "ok"}

    @app.get("/albums", response_model=list[AlbumSummary])
    async def get_albums(request: Request) -> list[AlbumSummary]:
        rows = await asyncio.to_thread(media_store.list_albums)
        result: list[AlbumSummary] = []
        for row in rows:
            updated_at = datetime.fromtimestamp(row["updated_at"])
            cover_thumbnail_url: Optional[str] = None
            cover_image_url: Optional[str] = None
            cover_id = row["cover_image_id"]
            if cover_id:
                cover_thumbnail_url = str(
                    request.url_for(
                        "get_thumbnail_image", album_id=row["id"], image_id=cover_id
                    )
                )
                cover_image_url = str(
                    request.url_for(
                        "get_original_image", album_id=row["id"], image_id=cover_id
                    )
                )

            result.append(
                AlbumSummary(
                    id=row["id"],
                    title=row["title"],
                    image_count=row["image_count"],
                    cover_image_id=cover_id,
                    updated_at=updated_at,
                    cover_thumbnail_url=cover_thumbnail_url,
                    cover_image_url=cover_image_url,
                )
            )
        return result

    @app.get("/albums/{album_id:path}", response_model=PaginatedImages)
    async def get_album(
        album_id: str,
        request: Request,
        page: int = Query(1, ge=1),
        page_size: int = Query(60, ge=1, le=500),
    ) -> PaginatedImages:
        album_row = await asyncio.to_thread(media_store.get_album, album_id)
        if not album_row:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND, detail="Album not found"
            )

        offset = (page - 1) * page_size
        images_rows = await asyncio.to_thread(
            media_store.list_album_images, album_id, offset, page_size
        )
        total = await asyncio.to_thread(media_store.count_album_images, album_id)

        album_summary = _build_album_summary(request, album_row)
        items = [_build_image_item(request, row) for row in images_rows]

        return PaginatedImages(
            album=album_summary,
            items=items,
            page=page,
            page_size=page_size,
            total=total,
        )

    @app.get("/albums/{album_id:path}/images/{image_id}", response_model=ImageItem)
    async def get_album_image(
        album_id: str, image_id: str, request: Request
    ) -> ImageItem:
        row = await asyncio.to_thread(media_store.get_image, album_id, image_id)
        if not row:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND, detail="Image not found"
            )
        return _build_image_item(request, row)

    @app.get("/images/{album_id:path}/{image_id}/thumbnail", name="get_thumbnail_image")
    async def get_thumbnail_image(album_id: str, image_id: str) -> FileResponse:
        row = await asyncio.to_thread(media_store.get_image, album_id, image_id)
        if not row:
            logger.warning(
                "Thumbnail requested for missing image %s/%s", album_id, image_id
            )
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND, detail="Image not found"
            )
        thumb_path = media_store.get_thumbnail_path(album_id, image_id)
        try:
            original_path = media_store.get_image_path(album_id, image_id)
        except FileNotFoundError:
            logger.warning(
                "Thumbnail requested but original image missing for %s/%s",
                album_id,
                image_id,
            )
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND, detail="Image file missing"
            ) from None
        if (
            not thumb_path.exists()
            or thumb_path.stat().st_mtime < original_path.stat().st_mtime
        ):
            logger.info(
                "Generating thumbnail on-demand for %s/%s at %s",
                album_id,
                image_id,
                thumb_path,
            )
            await asyncio.to_thread(_generate_thumbnail_sync, original_path, thumb_path)
        return FileResponse(thumb_path)

    @app.get("/images/{album_id:path}/{image_id}")
    async def get_original_image(album_id: str, image_id: str) -> FileResponse:
        row = await asyncio.to_thread(media_store.get_image, album_id, image_id)
        if not row:
            logger.warning(
                "Original requested for missing image %s/%s", album_id, image_id
            )
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND, detail="Image not found"
            )
        try:
            file_path = media_store.get_image_path(album_id, image_id)
        except FileNotFoundError:
            logger.warning(
                "Original requested but image file missing for %s/%s",
                album_id,
                image_id,
            )
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND, detail="Image file missing"
            ) from None
        return FileResponse(file_path)

    @app.get("/search", response_model=SearchResponse)
    async def search_images(
        request: Request,
        q: str = Query(..., min_length=2),
        page: int = Query(1, ge=1),
        page_size: int = Query(60, ge=1, le=200),
    ) -> SearchResponse:
        offset = (page - 1) * page_size
        rows, total = await asyncio.to_thread(
            media_store.search_images, q, page_size, offset
        )
        items = [_build_image_item(request, row) for row in rows]
        return SearchResponse(
            query=q, items=items, total=total, page=page, page_size=page_size
        )

    @app.post("/maintenance/rescan")
    async def trigger_rescan() -> dict[str, float | int]:
        stats = await asyncio.to_thread(media_store.rebuild_index)
        return stats

    return app


async def _periodic_rescan() -> None:
    try:
        while True:
            await asyncio.sleep(settings.rescan_interval_minutes * 60)
            try:
                logger.info("Running periodic dataset rescan")
                await asyncio.to_thread(media_store.rebuild_index)
            except Exception as exc:
                logger.exception("Periodic rescan failed: %s", exc)
    except asyncio.CancelledError:
        logger.info("Periodic rescan task cancelled")
        raise


def _build_album_summary(request: Request, row) -> AlbumSummary:
    cover_thumbnail_url: Optional[str] = None
    cover_image_url: Optional[str] = None
    cover_id = row["cover_image_id"]
    if cover_id:
        cover_thumbnail_url = str(
            request.url_for(
                "get_thumbnail_image", album_id=row["id"], image_id=cover_id
            )
        )
        cover_image_url = str(
            request.url_for("get_original_image", album_id=row["id"], image_id=cover_id)
        )

    return AlbumSummary(
        id=row["id"],
        title=row["title"],
        image_count=row["image_count"],
        cover_image_id=cover_id,
        updated_at=datetime.fromtimestamp(row["updated_at"]),
        cover_thumbnail_url=cover_thumbnail_url,
        cover_image_url=cover_image_url,
    )


def _build_image_item(request: Request, row) -> ImageItem:
    original_url = request.url_for(
        "get_original_image", album_id=row["album_id"], image_id=row["id"]
    )
    thumbnail_url = request.url_for(
        "get_thumbnail_image", album_id=row["album_id"], image_id=row["id"]
    )
    share_url = original_url
    return ImageItem(
        album_id=row["album_id"],
        image_id=row["id"],
        file_name=row["file_name"],
        caption=row["caption"],
        description=row["description"],
        width=row["width"],
        height=row["height"],
        size_bytes=row["size_bytes"],
        mtime=row["mtime"],
        original_url=str(original_url),
        thumbnail_url=str(thumbnail_url),
        share_url=str(share_url),
    )


def _generate_thumbnail_sync(original_path: Path, thumb_path: Path) -> None:
    from PIL import Image

    thumb_path = Path(thumb_path)
    thumb_path.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(original_path) as img:
        img.thumbnail(settings.thumbnail_size)
        img.convert("RGB").save(thumb_path, format="JPEG", optimize=True, quality=85)


app = create_app()


if __name__ == "__main__":  # pragma: no cover
    import uvicorn

    uvicorn.run("app.main:app", host="0.0.0.0", port=8000, reload=True)
