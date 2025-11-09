from __future__ import annotations

import logging
import threading
from dataclasses import dataclass
from pathlib import Path
from queue import Queue, Empty
from typing import Tuple

from PIL import Image


logger = logging.getLogger(__name__)


@dataclass
class ThumbnailJob:
    source_path: Path
    target_path: Path
    size: Tuple[int, int]


class ThumbnailService:
    def __init__(self, workers: int = 2) -> None:
        self._queue: Queue[ThumbnailJob | None] = Queue()
        self._stop_event = threading.Event()
        self._workers: list[threading.Thread] = []
        self._workers_count = max(workers, 1)

    def start(self) -> None:
        for idx in range(self._workers_count):
            worker = threading.Thread(target=self._worker, name=f"thumbnail-worker-{idx}", daemon=True)
            worker.start()
            self._workers.append(worker)
        logger.info("Thumbnail service started with %d workers", self._workers_count)

    def stop(self) -> None:
        self._stop_event.set()
        for _ in self._workers:
            self._queue.put(None)
        for worker in self._workers:
            worker.join(timeout=2)
        logger.info("Thumbnail service stopped")

    def schedule(self, source_path: Path, target_path: Path, size: Tuple[int, int]) -> None:
        if self._stop_event.is_set():
            return
        target_path.parent.mkdir(parents=True, exist_ok=True)
        job = ThumbnailJob(source_path=source_path, target_path=target_path, size=size)
        self._queue.put(job)

    def _worker(self) -> None:
        while not self._stop_event.is_set():
            try:
                job = self._queue.get(timeout=1)
            except Empty:
                continue

            if job is None:
                self._queue.task_done()
                break

            try:
                self._generate_thumbnail(job)
            except Exception as exc:  # pragma: no cover - log unexpected errors
                logger.exception("Failed to generate thumbnail for %s: %s", job.source_path, exc)
            finally:
                self._queue.task_done()

    @staticmethod
    def _generate_thumbnail(job: ThumbnailJob) -> None:
        with Image.open(job.source_path) as img:
            img.thumbnail(job.size)
            img.convert("RGB").save(job.target_path, format="JPEG", optimize=True, quality=85)

