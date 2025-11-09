from __future__ import annotations

import os
from pathlib import Path
from typing import Tuple

from pydantic import BaseModel, Field


class Settings(BaseModel):
    dataset_root: Path = Field(default_factory=lambda: Path(__file__).resolve().parents[2] / "dataset")
    cache_dir: Path = Field(default_factory=lambda: Path(__file__).resolve().parents[2] / "cache")
    thumbnail_dir_name: str = "thumbnails"
    thumbnail_size: Tuple[int, int] = (320, 320)
    rescan_interval_minutes: int = 30
    allowed_extensions: Tuple[str, ...] = ("jpg", "jpeg", "png", "webp")

    class Config:
        arbitrary_types_allowed = True


def load_settings() -> Settings:
    default_settings = Settings()

    dataset_root = Path(os.getenv("DATASET_ROOT", default_settings.dataset_root))
    cache_dir = Path(os.getenv("CACHE_DIR", default_settings.cache_dir))
    thumbnail_dir_name = os.getenv("THUMBNAIL_DIR_NAME", default_settings.thumbnail_dir_name)
    thumbnail_size_str = os.getenv("THUMBNAIL_SIZE", "")

    if thumbnail_size_str:
        parts = thumbnail_size_str.split("x")
        if len(parts) == 2:
            try:
                thumbnail_size = (int(parts[0]), int(parts[1]))
            except ValueError:
                thumbnail_size = default_settings.thumbnail_size
        else:
            thumbnail_size = default_settings.thumbnail_size
    else:
        thumbnail_size = default_settings.thumbnail_size

    return Settings(
        dataset_root=dataset_root,
        cache_dir=cache_dir,
        thumbnail_dir_name=thumbnail_dir_name,
        thumbnail_size=thumbnail_size,
    )
