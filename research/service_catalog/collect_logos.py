#!/usr/bin/env python3
"""Collect service icons exposed by provider-owned websites.

The script keeps provenance and quality metadata. It does not imply permission
to redistribute a provider's trademark in the production application.
"""

from __future__ import annotations

import csv
import hashlib
import io
import re
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urljoin, urlparse

from PIL import Image, ImageDraw, ImageFont
import requests


ROOT = Path(__file__).resolve().parent
CSV_PATH = ROOT / "services.csv"
LOGO_DIR = ROOT / "logos"
CONTACT_SHEET = ROOT / "logo_contact_sheet.png"
USER_AGENT = (
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
    "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130 Safari/537.36 "
    "SubscriptionTrackerCatalogResearch/1.0"
)
MAX_BYTES = 5 * 1024 * 1024
TIMEOUT = 15
NEW_FIELDS = [
    "logo_local_path",
    "logo_source_url",
    "logo_status",
    "logo_mime_type",
    "logo_source_width",
    "logo_source_height",
    "logo_sha256",
    "logo_rights_status",
    "logo_review_notes",
]
APP_STORE_OVERRIDES = {
    "crunchyroll": "https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/5a/28/e3/5a28e3e9-2af0-c1ac-fc9c-aadb235bd1a9/AppIcon-0-0-1x_U007epad-0-1-0-85-220.png/512x512bb.jpg",
    "paramount_plus": "https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/3f/8b/f6/3f8bf654-12ad-3d7f-239f-de856b2050cb/P_U002bAppIcon-0-0-1x_U007emarketing-0-8-0-0-85-220.png/512x512bb.jpg",
    "coupang_wow": "https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/f3/bc/f5/f3bcf54e-d531-6885-e07e-ef329db9b12a/AppIcon-0-0-1x_U007emarketing-0-11-0-sRGB-85-220.png/512x512bb.jpg",
    "osn_plus": "https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/2a/7e/1f/2a7e1fe9-3bd9-bc2b-7e73-f5f00e6c5486/AppIcon-0-0-1x_U007epad-0-1-0-85-220.png/512x512bb.jpg",
    "itvx_premium": "https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/d8/48/c9/d848c9c9-8d67-2f08-8dd9-c41aeff78cf2/ITVX-0-0-1x_U007epad-0-1-0-sRGB-85-220.png/512x512bb.jpg",
    "filmin": "https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/9d/ca/76/9dca769e-ac84-98ed-a670-bf912821dc40/AppIcon-0-0-1x_U007emarketing-0-8-0-0-85-220.png/512x512bb.jpg",
    "nlziet": "https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/18/2a/dc/182adc2e-5f26-2803-61af-24695c6fe4dc/AppIcon-0-0-1x_U007emarketing-0-8-0-85-220.png/512x512bb.jpg",
    "swiggy_one": "https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/36/f2/e3/36f2e33e-6ee3-ecb5-5601-cdf947014f6c/AppIcon-0-0-1x_U007epad-0-1-0-85-220.png/512x512bb.jpg",
    "hulu": "https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/d8/fa/27/d8fa27eb-7f32-fe16-8853-992a057248ce/HuluAppIcon-0-0-1x_U007emarketing-0-8-0-85-220.png/512x512bb.jpg",
}


class IconLinkParser(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.links: list[tuple[int, str]] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        if tag.lower() != "link":
            return
        values = {key.lower(): value or "" for key, value in attrs}
        rel = values.get("rel", "").lower()
        href = values.get("href", "")
        if not href or "icon" not in rel:
            return
        score = 20
        if "apple-touch-icon" in rel:
            score += 80
        if "mask-icon" in rel:
            score -= 15
        sizes = values.get("sizes", "")
        dimensions = [int(value) for value in re.findall(r"\d+", sizes)]
        if dimensions:
            score += min(max(dimensions), 512)
        if href.lower().endswith((".png", ".webp", ".jpg", ".jpeg")):
            score += 20
        self.links.append((score, href))


def fetch(url: str) -> tuple[bytes, str, str]:
    response = requests.get(
        url,
        timeout=TIMEOUT,
        headers={"User-Agent": USER_AGENT, "Accept": "*/*"},
        allow_redirects=True,
    )
    response.raise_for_status()
    length = response.headers.get("Content-Length")
    if length and int(length) > MAX_BYTES:
        raise ValueError("asset exceeds size limit")
    data = response.content
    if len(data) > MAX_BYTES:
        raise ValueError("asset exceeds size limit")
    content_type = response.headers.get("Content-Type", "").split(";", 1)[0]
    return data, content_type, response.url


def discover_candidates(page_url: str) -> list[str]:
    candidates: list[str] = []
    try:
        data, content_type, resolved = fetch(page_url)
        if "html" in content_type and len(data) <= MAX_BYTES:
            parser = IconLinkParser()
            parser.feed(data.decode("utf-8", errors="ignore"))
            for _, href in sorted(parser.links, reverse=True):
                candidates.append(urljoin(resolved, href))
        origin = f"{urlparse(resolved).scheme}://{urlparse(resolved).netloc}"
    except Exception:
        parsed = urlparse(page_url)
        origin = f"{parsed.scheme or 'https'}://{parsed.netloc}"
    candidates.extend(
        [
            urljoin(origin, "/apple-touch-icon.png"),
            urljoin(origin, "/apple-touch-icon-precomposed.png"),
            urljoin(origin, "/favicon.png"),
            urljoin(origin, "/favicon.ico"),
        ]
    )
    seen: set[str] = set()
    return [url for url in candidates if not (url in seen or seen.add(url))]


def decode_image(data: bytes) -> tuple[Image.Image, int, int, str]:
    with Image.open(io.BytesIO(data)) as image:
        image.seek(0)
        width, height = image.size
        source_format = (image.format or "PNG").lower()
        converted = image.convert("RGBA")
    return converted, width, height, source_format


def normalize_logo(image: Image.Image) -> Image.Image:
    canvas = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    working = image.copy()
    working.thumbnail((224, 224), Image.Resampling.LANCZOS)
    x = (256 - working.width) // 2
    y = (256 - working.height) // 2
    canvas.alpha_composite(working, (x, y))
    return canvas


def collect_one(record: dict[str, str]) -> tuple[str, dict[str, str]]:
    service_id = record["service_id"]
    existing_path = ROOT.parent.parent / record.get("logo_local_path", "")
    if (
        record.get("logo_status", "").startswith("collected")
        and service_id != "hulu"
        and existing_path.is_file()
    ):
        return service_id, {field: record.get(field, "") for field in NEW_FIELDS}
    result = {field: "" for field in NEW_FIELDS}
    result["logo_rights_status"] = "trademark_review_required"
    errors: list[str] = []
    # Hulu redirects visitors outside the US to Disney properties, so its
    # provider-site favicon is not a reliable service identifier here.
    candidates = [] if service_id == "hulu" else discover_candidates(record["official_url"])
    for candidate in candidates:
        try:
            data, mime_type, resolved = fetch(candidate)
            image, width, height, source_format = decode_image(data)
            if width < 16 or height < 16:
                raise ValueError("asset is smaller than 16px")
            normalized = normalize_logo(image)
            target = LOGO_DIR / f"{service_id}.png"
            normalized.save(target, format="PNG", optimize=True)
            digest = hashlib.sha256(target.read_bytes()).hexdigest()
            low_resolution = min(width, height) < 128
            result.update(
                {
                    "logo_local_path": f"research/service_catalog/logos/{service_id}.png",
                    "logo_source_url": resolved,
                    "logo_status": "collected_low_resolution" if low_resolution else "collected_review_required",
                    "logo_mime_type": mime_type or f"image/{source_format}",
                    "logo_source_width": str(width),
                    "logo_source_height": str(height),
                    "logo_sha256": digest,
                    "logo_review_notes": (
                        "Provider-site icon collected, but resolution is below 128px. Replace before production use."
                        if low_resolution
                        else "Provider-site icon collected. Confirm current branding and redistribution rights before production use."
                    ),
                }
            )
            return service_id, result
        except (requests.RequestException, TimeoutError, ValueError, OSError) as error:
            errors.append(f"{candidate}: {type(error).__name__}")
        except Exception as error:
            errors.append(f"{candidate}: {type(error).__name__}")
    override = APP_STORE_OVERRIDES.get(service_id)
    if override:
        try:
            data, mime_type, resolved = fetch(override)
            image, width, height, source_format = decode_image(data)
            target = LOGO_DIR / f"{service_id}.png"
            normalize_logo(image).save(target, format="PNG", optimize=True)
            result.update(
                {
                    "logo_local_path": f"research/service_catalog/logos/{service_id}.png",
                    "logo_source_url": resolved,
                    "logo_status": "collected_app_store_review_required",
                    "logo_mime_type": mime_type or f"image/{source_format}",
                    "logo_source_width": str(width),
                    "logo_source_height": str(height),
                    "logo_sha256": hashlib.sha256(target.read_bytes()).hexdigest(),
                    "logo_review_notes": "Official provider App Store listing icon used because the provider website exposed no usable service icon. Confirm branding and redistribution rights before production use.",
                }
            )
            return service_id, result
        except Exception as error:
            errors.append(f"{override}: {type(error).__name__}")
    result["logo_status"] = "missing_manual_research"
    result["logo_review_notes"] = "No usable raster icon was exposed by the official site. Manual brand-asset research is required."
    if errors:
        result["logo_review_notes"] += f" Attempts: {len(errors)}."
    return service_id, result


def write_contact_sheet(records: list[dict[str, str]]) -> None:
    columns = 6
    cell_width = 260
    cell_height = 330
    rows = (len(records) + columns - 1) // columns
    sheet = Image.new("RGB", (columns * cell_width, rows * cell_height), "#F5F6FA")
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default(size=16)
    small = ImageFont.load_default(size=13)
    for index, record in enumerate(records):
        x = (index % columns) * cell_width
        y = (index // columns) * cell_height
        draw.rounded_rectangle((x + 8, y + 8, x + cell_width - 8, y + cell_height - 8), radius=18, fill="white", outline="#D8DCE5", width=2)
        logo_path = ROOT.parent.parent / record.get("logo_local_path", "")
        if record.get("logo_local_path") and logo_path.exists():
            with Image.open(logo_path) as logo:
                display = logo.convert("RGBA")
                display.thumbnail((180, 180), Image.Resampling.LANCZOS)
                sheet.paste(display, (x + (cell_width - display.width) // 2, y + 35), display)
        else:
            draw.rectangle((x + 60, y + 35, x + 200, y + 175), fill="#FBE9E7", outline="#E66B62")
            draw.text((x + 91, y + 98), "MISSING", fill="#B42318", font=small)
        draw.text((x + 18, y + 230), record["display_name"][:30], fill="#17223B", font=font)
        draw.text((x + 18, y + 260), record.get("logo_status", "")[:35], fill="#667085", font=small)
        dimensions = f"{record.get('logo_source_width', '')}x{record.get('logo_source_height', '')}".strip("x")
        draw.text((x + 18, y + 285), dimensions, fill="#667085", font=small)
    sheet.save(CONTACT_SHEET, format="PNG", optimize=True)


def main() -> None:
    LOGO_DIR.mkdir(parents=True, exist_ok=True)
    with CSV_PATH.open(newline="", encoding="utf-8") as handle:
        reader = csv.DictReader(handle)
        records = list(reader)
        original_fields = list(reader.fieldnames or [])
    with ThreadPoolExecutor(max_workers=8) as executor:
        futures = {executor.submit(collect_one, record): record["service_id"] for record in records}
        results: dict[str, dict[str, str]] = {}
        for future in as_completed(futures):
            service_id, metadata = future.result()
            results[service_id] = metadata
            print(service_id, metadata["logo_status"], flush=True)
            time.sleep(0.02)
    for record in records:
        record.update(results[record["service_id"]])
    fields = [field for field in original_fields if field not in NEW_FIELDS] + NEW_FIELDS
    with CSV_PATH.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, quoting=csv.QUOTE_ALL)
        writer.writeheader()
        writer.writerows(records)
    write_contact_sheet(records)
    collected = sum(record["logo_status"].startswith("collected") for record in records)
    low_resolution = sum(record["logo_status"] == "collected_low_resolution" for record in records)
    missing = sum(record["logo_status"] == "missing_manual_research" for record in records)
    print(f"SUMMARY collected={collected} low_resolution={low_resolution} missing={missing}")


if __name__ == "__main__":
    main()
