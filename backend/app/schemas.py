from __future__ import annotations

from datetime import datetime
from typing import List, Optional

from pydantic import BaseModel


class AlbumSummary(BaseModel):
    id: str
    title: str
    image_count: int
    cover_image_id: Optional[str] = None
    updated_at: datetime
    cover_thumbnail_url: Optional[str] = None
    cover_image_url: Optional[str] = None


class ImageItem(BaseModel):
    album_id: str
    image_id: str
    file_name: str
    caption: Optional[str] = None
    description: Optional[str] = None
    width: Optional[int] = None
    height: Optional[int] = None
    size_bytes: int
    mtime: float
    original_url: str
    thumbnail_url: str
    share_url: str


class PaginatedImages(BaseModel):
    album: AlbumSummary
    items: List[ImageItem]
    page: int
    page_size: int
    total: int


class SearchResponse(BaseModel):
    query: str
    items: List[ImageItem]
    total: int
    page: int
    page_size: int

