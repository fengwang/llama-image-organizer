## Image Organizer

A full-stack gallery application for browsing large image datasets. The image annotation generates image titles and descriptions with the help of a local multimodal LLM. The backend loads album metadata from disk, builds an efficient index, and serves thumbnails plus full-resolution images over HTTP. The Flutter frontend consumes the backend APIs to present a responsive gallery UI optimised for web and mobile, with direct-link sharing for every image.


### Project Layout

- `backend/` — FastAPI service with SQLite-backed metadata cache, thumbnail generator, and REST APIs.
- `frontend/` — Flutter application targeting web/mobile with album grid, search, pagination, and share actions.
- `dataset/` — Example read-only dataset; every nested subdirectory is treated as an album containing `<hash>.(png|jpg|jpeg|webp)` plus companion JSON metadata.
- `cache/` — Writable directory where the backend stores SQLite index and thumbnails.
- `docker-compose.yml` — Multi-service orchestration for backend and frontend containers (not including the image annotation).
- `image-annotation/` — Annotate images with descriptions and titles using a local LLM model, and organize them into an album with a json annotation file.
- `misc`/ — Miscellaneous assets like architecture overview diagram and sample dataset


### Backend Highlights

- FastAPI + asyncio with CORS enabled for the Flutter frontend.
- Startup scan recursively walks `DATASET_ROOT`, building/updating a SQLite index (`cache/media_index.db`) with album + image metadata for every nested folder.
- Albums are identified by POSIX-style relative paths (for example `events/2024/spring`); API clients must URL-encode `album_id` values when making requests.
- Background thumbnail workers pre-generate JPEG thumbnails to `cache/thumbnails/<album_path>/<image>.jpg`.
- HTTP endpoints:
  - `GET /health`
  - `GET /albums`
  - `GET /albums/{album_id}` (paginated)
  - `GET /albums/{album_id}/images/{image_id}`
  - `GET /images/{album_id}/{image_id}` (full image)
  - `GET /images/{album_id}/{image_id}/thumbnail`
  - `GET /search?q=...`
  - `POST /maintenance/rescan`
- Periodic rescan task (configurable via `rescan_interval_minutes`) keeps the index aligned with external dataset updates.
- Environment variables:
  - `DATASET_ROOT` (default `../dataset`)
  - `CACHE_DIR` (default `../cache`)
  - `THUMBNAIL_SIZE` (e.g. `320x320`)

Run locally:

```bash
pip install -r backend/requirements.txt
PYTHONPATH=backend uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

### Frontend Highlights

- Built with Flutter, supports adaptive layouts for phones/tablets/desktop browsers.
- Album explorer works like a folder browser: top-level view lists immediate sub-albums, breadcrumbs let you drill into nested folders, and tapping a leaf album opens its detail view with infinite scroll pagination.
- Search bar hits the backend `/search` endpoint and renders results horizontally.
- Image viewer dialog supports zoom/pan (`InteractiveViewer`), link copy, and share via `share_plus`.
- Backend base URL supplied through `--dart-define=BACKEND_URL=...` (defaults to `http://localhost:8000`).
    - You **must** update it to point to your backend service if it's not running locally.


Run locally (after installing Flutter SDK):

```bash
cd frontend
flutter pub get
flutter run -d chrome --dart-define=BACKEND_URL=http://localhost:8000
```

### Docker

Build and start both services (backend on port 8000, frontend on 8080):

```bash
docker compose up --build
```

Ensure the host dataset directory remains mounted read-only (`./dataset:/data/dataset:ro`). The backend writes thumbnails/indexes to `./cache`, which is mounted read-write.

### Image Annotation

Build the image annotation tool Docker image:

```
docker build -f ./image-annotation/Dockerfile -t image-annotation .
```

Run the image annotation tool, mounting input and output folders:

```
docker run --rm -it -e API_KEY=ollama -e BASE_URL=http://192.168.1.197:10027/v1 -e MODEL=qwen3-vl:8b-instruct-bf16 -v $(pwd)/misc/demo-input-folder:/input -v $(pwd)/misc/demo-output-folder:/output image-annotation
```

In which the `BASE_URL` points to your local LLM server, and the input folder contains raw images. The tool will generate hashed filenames for each image and create companion JSON metadata files with titles and descriptions.


Sample output:

```
Found 6 images in /input
/input/photo_2024-06-02_11-57-52.jpg -> /output/5d8a33349e3063444be6806f6cfbc56b.jpg, /output/5d8a33349e3063444be6806f6cfbc56b.json
/input/1746430750012.png -> /output/7bdb9244a39aec0b46eab26ce4ae2342.png, /output/7bdb9244a39aec0b46eab26ce4ae2342.json
/input/2y33k9xbs5yru95atuoh0fth4.jpg -> /output/912ac46fa903e79515313566bb80d46c.jpg, /output/912ac46fa903e79515313566bb80d46c.json
/input/IMG_0986.jpg -> /output/e9804edbb300fed1a4b539f8bdf49b9c.jpg, /output/e9804edbb300fed1a4b539f8bdf49b9c.json
/input/subfolder/00471-18.png -> /output/ba4a00869d3f559b8e2d9a1904882f39.png, /output/ba4a00869d3f559b8e2d9a1904882f39.json
/input/subfolder/00043-4131758964.png -> /output/85bb1152e0bca2943a5ffec9f4644ef9.png, /output/85bb1152e0bca2943a5ffec9f4644ef9.json
```

### Pipeline Overview

![Pipeline Overview](./misc/overview.png)


#### Raw Images
We start with a folder of raw images in various formats (JPEG, PNG, WEBP, etc). These images can be organized into subfolders as desired. We might have more than terabytes of images.
A typical layout might look like the `misc/demo-input-folder`:

```
demo-input-folder
├── 1746430750012.png
├── 2y33k9xbs5yru95atuoh0fth4.jpg
├── IMG_0986.jpg
├── photo_2024-06-02_11-57-52.jpg
└── subfolder
    ├── 00043-4131758964.png
    └── 00471-18.png

2 directories, 6 files
```

#### Image Annotation
The image annotation tool processes each raw image, generating a unique hash-based filename and creating a companion JSON metadata file containing the title and description generated by the local LLM.
After running the annotation tool, we get an output folder like `misc/demo-output-folder`:

```
demo-output-folder
├── 5d8a33349e3063444be6806f6cfbc56b.jpg
├── 5d8a33349e3063444be6806f6cfbc56b.json
├── 7bdb9244a39aec0b46eab26ce4ae2342.json
├── 7bdb9244a39aec0b46eab26ce4ae2342.png
├── 85bb1152e0bca2943a5ffec9f4644ef9.json
├── 85bb1152e0bca2943a5ffec9f4644ef9.png
├── 912ac46fa903e79515313566bb80d46c.jpg
├── 912ac46fa903e79515313566bb80d46c.json
├── ba4a00869d3f559b8e2d9a1904882f39.json
├── ba4a00869d3f559b8e2d9a1904882f39.png
├── e9804edbb300fed1a4b539f8bdf49b9c.jpg
└── e9804edbb300fed1a4b539f8bdf49b9c.json

1 directory, 12 files
```


#### HTTP Backend serving Albums

A quick start backend service scans the dataset folder, builds an index, and serves images + thumbnails over HTTP.



#### Flutter Frontend Gallery

A Flutter web/mobile app consumes the backend APIs to present a responsive gallery UI with album browsing, search, pagination, and image viewer.




### Notes & Next Steps

- We might have terabytes of images in a same folder after annotation, consider organizing them into subfolders for better manageability.
- Thumbnails are generated lazily on first use and stored permanently; delete `cache/thumbnails` to regenerate.
- Use the breadcrumb navigation in the Albums screen to move between parent and child folders when browsing nested datasets.
- The SQLite index is rebuilt on startup; use `/maintenance/rescan` (POST) to trigger manual refresh.
- The Flutter web client auto-targets the same host on port `8000`; override via `--dart-define=BACKEND_URL=...` during `flutter build` if needed.
- For large datasets consider enabling HTTP caching/proxies in front of the backend, or extending the API with streaming pagination cursors.






