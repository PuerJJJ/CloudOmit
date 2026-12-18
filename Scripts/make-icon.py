from __future__ import annotations

import math
import shutil
import subprocess
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter


LOGICAL_SIZE = 1024.0
MASTER_WORK_SIZE = 2048
SMALL_WORK_SIZE = 1024
SQUIRCLE_EXPONENT = 5.0
SQUIRCLE_HALF_SIZE = 412.0
SQUIRCLE_CENTER = 512.0


def logical_axis(work_size: int) -> np.ndarray:
    return (
        np.arange(work_size, dtype=np.float32) + 0.5
    ) * np.float32(LOGICAL_SIZE / work_size)


def superellipse_alpha(
    x_grid: np.ndarray,
    y_grid: np.ndarray,
    work_size: int,
    half_size: float = SQUIRCLE_HALF_SIZE,
    center_x: float = SQUIRCLE_CENTER,
    center_y: float = SQUIRCLE_CENTER,
) -> np.ndarray:
    normalized_x = np.abs((x_grid - center_x) / half_size)
    normalized_y = np.abs((y_grid - center_y) / half_size)
    radius = np.power(
        np.power(normalized_x, SQUIRCLE_EXPONENT)
        + np.power(normalized_y, SQUIRCLE_EXPONENT),
        1.0 / SQUIRCLE_EXPONENT,
    )
    safe_radius = np.maximum(radius, 1e-4)
    logical_distance = (
        (1.0 - radius)
        * half_size
        / np.power(safe_radius, SQUIRCLE_EXPONENT - 1.0)
    )
    pixel_distance = logical_distance * np.float32(work_size / LOGICAL_SIZE)
    return np.clip(pixel_distance + 0.5, 0.0, 1.0).astype(np.float32)


def alpha_to_mask(alpha: np.ndarray) -> Image.Image:
    encoded = np.clip(alpha * 255.0 + 0.5, 0.0, 255.0).astype(np.uint8)
    return Image.fromarray(encoded, mode="L")


def mask_to_alpha(mask: Image.Image) -> np.ndarray:
    return np.asarray(mask, dtype=np.float32) / 255.0


def shifted_alpha(alpha: np.ndarray, offset_x: int, offset_y: int) -> np.ndarray:
    shifted = ImageChops.offset(alpha_to_mask(alpha), offset_x, offset_y)
    return mask_to_alpha(shifted)


def blurred_alpha(alpha: np.ndarray, radius: float) -> np.ndarray:
    if radius <= 0.0:
        return alpha
    blurred = alpha_to_mask(alpha).filter(ImageFilter.GaussianBlur(radius))
    return mask_to_alpha(blurred)


def smoothstep(edge_zero: float, edge_one: float, value: np.ndarray) -> np.ndarray:
    progress = np.clip(
        (value - edge_zero) / (edge_one - edge_zero), 0.0, 1.0
    )
    return progress * progress * (3.0 - 2.0 * progress)


def linear_color_gradient(
    gradient_position: np.ndarray,
    stops: list[tuple[float, tuple[float, float, float]]],
) -> np.ndarray:
    stop_positions = np.asarray([stop[0] for stop in stops], dtype=np.float32)
    result = np.empty(gradient_position.shape + (3,), dtype=np.float32)
    for channel in range(3):
        stop_values = np.asarray(
            [stop[1][channel] for stop in stops], dtype=np.float32
        )
        result[..., channel] = np.interp(
            gradient_position, stop_positions, stop_values
        ).astype(np.float32)
    return result


def rgba_from_rgb_and_alpha(
    rgb: np.ndarray | tuple[float, float, float],
    alpha: np.ndarray,
) -> Image.Image:
    height, width = alpha.shape
    encoded = np.empty((height, width, 4), dtype=np.uint8)
    if isinstance(rgb, np.ndarray):
        encoded[..., :3] = np.clip(
            rgb * 255.0 + 0.5, 0.0, 255.0
        ).astype(np.uint8)
    else:
        encoded[..., :3] = np.asarray(rgb, dtype=np.float32) * 255.0
    encoded[..., 3] = np.clip(
        alpha * 255.0 + 0.5, 0.0, 255.0
    ).astype(np.uint8)
    return Image.fromarray(encoded, mode="RGBA")


def overlay_color(
    base_rgb: np.ndarray,
    overlay_rgb: tuple[float, float, float],
    overlay_alpha: np.ndarray,
) -> np.ndarray:
    clamped_alpha = np.clip(overlay_alpha, 0.0, 1.0)[..., None]
    overlay_color = np.asarray(overlay_rgb, dtype=np.float32)[None, None, :]
    return base_rgb * (1.0 - clamped_alpha) + overlay_color * clamped_alpha


def screen_color(
    base_rgb: np.ndarray,
    glow_rgb: tuple[float, float, float],
    glow_alpha: np.ndarray,
) -> np.ndarray:
    clamped_alpha = np.clip(glow_alpha, 0.0, 1.0)[..., None]
    glow_color = np.asarray(glow_rgb, dtype=np.float32)[None, None, :]
    return 1.0 - (1.0 - base_rgb) * (1.0 - glow_color * clamped_alpha)


def draw_to_mask(work_size: int, draw_callback) -> Image.Image:
    mask = Image.new("L", (work_size, work_size), 0)
    drawer = ImageDraw.Draw(mask)
    draw_callback(drawer, work_size / LOGICAL_SIZE)
    return mask


def build_cloud_masks(work_size: int, small_optical: bool) -> tuple[Image.Image, Image.Image]:
    scale = work_size / LOGICAL_SIZE

    def draw_cloud(drawer: ImageDraw.ImageDraw, coordinate_scale: float) -> None:
        def scaled_box(left: float, top: float, right: float, bottom: float):
            return (
                left * coordinate_scale,
                top * coordinate_scale,
                right * coordinate_scale,
                bottom * coordinate_scale,
            )

        drawer.rounded_rectangle(
            scaled_box(246.0, 497.0, 782.0, 652.0),
            radius=78.0 * coordinate_scale,
            fill=255,
        )
        drawer.ellipse(
            scaled_box(246.0, 434.0, 460.0, 648.0), fill=255
        )
        drawer.ellipse(
            scaled_box(351.0, 288.0, 637.0, 574.0), fill=255
        )
        drawer.ellipse(
            scaled_box(532.0, 387.0, 782.0, 637.0), fill=255
        )

    cloud_mask = draw_to_mask(work_size, draw_cloud)
    softening_radius = 8.0 * scale
    cloud_mask = cloud_mask.filter(ImageFilter.GaussianBlur(softening_radius))
    cloud_mask = cloud_mask.point(lambda value: 255 if value >= 128 else 0)

    if small_optical:
        minus_box = (556.0, 506.0, 724.0, 568.0)
        minus_radius = 31.0
    else:
        minus_box = (566.0, 510.0, 724.0, 557.0)
        minus_radius = 23.5

    def draw_minus(drawer: ImageDraw.ImageDraw, coordinate_scale: float) -> None:
        drawer.rounded_rectangle(
            tuple(value * coordinate_scale for value in minus_box),
            radius=minus_radius * coordinate_scale,
            fill=255,
        )

    minus_mask = draw_to_mask(work_size, draw_minus)
    cloud_cut_mask = ImageChops.subtract(cloud_mask, minus_mask)
    return cloud_mask, cloud_cut_mask


def render_artwork(work_size: int, small_optical: bool = False) -> Image.Image:
    scale = work_size / LOGICAL_SIZE
    axis = logical_axis(work_size)
    x_grid = axis[None, :]
    y_grid = axis[:, None]

    tile_alpha = superellipse_alpha(x_grid, y_grid, work_size)
    tile_mask = alpha_to_mask(tile_alpha)

    tile_offset_x = np.clip((x_grid - 100.0) / 824.0, 0.0, 1.0)
    tile_offset_y = np.clip((y_grid - 100.0) / 824.0, 0.0, 1.0)
    tile_mix = np.clip(0.60 * tile_offset_x + 0.40 * tile_offset_y, 0.0, 1.0)

    background_stops = [
        (0.00, (0.19, 0.85, 1.00)),
        (0.24, (0.06, 0.67, 0.96)),
        (0.52, (0.10, 0.42, 0.94)),
        (0.78, (0.22, 0.29, 0.85)),
        (1.00, (0.32, 0.24, 0.82)),
    ]
    tile_rgb = linear_color_gradient(tile_mix, background_stops)

    upper_left_bloom = np.exp(
        -0.5
        * (
            np.square((x_grid - 270.0) / 245.0)
            + np.square((y_grid - 205.0) / 210.0)
        )
    ).astype(np.float32)
    tile_rgb = screen_color(
        tile_rgb, (0.55, 0.96, 1.0), upper_left_bloom * 0.42
    )

    lower_right_depth = np.exp(
        -0.5
        * (
            np.square((x_grid - 820.0) / 275.0)
            + np.square((y_grid - 835.0) / 250.0)
        )
    ).astype(np.float32)
    tile_rgb = tile_rgb * (
        1.0 - 0.15 * lower_right_depth[..., None]
    )

    sweep_angle = math.radians(-11.0)
    sweep_dx = x_grid - 420.0
    sweep_dy = y_grid - 35.0
    sweep_rotated_x = sweep_dx * math.cos(sweep_angle) + sweep_dy * math.sin(
        sweep_angle
    )
    sweep_rotated_y = -sweep_dx * math.sin(sweep_angle) + sweep_dy * math.cos(
        sweep_angle
    )
    sweep_distance = np.sqrt(
        np.square(sweep_rotated_x / 610.0)
        + np.square(sweep_rotated_y / 300.0)
    )
    sweep_alpha = (
        smoothstep(1.10, 0.62, sweep_distance) * 0.105 * tile_alpha
    )
    tile_rgb = overlay_color(tile_rgb, (1.0, 1.0, 1.0), sweep_alpha)

    inset_gleam_field = np.exp(
        -0.5
        * (
            np.square((x_grid - 300.0) / 185.0)
            + np.square((y_grid - 168.0) / 62.0)
        )
    ).astype(np.float32)
    inset_gleam_alpha = inset_gleam_field * 0.12 * tile_alpha
    tile_rgb = overlay_color(
        tile_rgb, (0.93, 0.99, 1.0), inset_gleam_alpha
    )

    edge_width = max(1, round(5.0 * scale))
    left_top_edge = np.maximum(
        np.clip(tile_alpha - shifted_alpha(tile_alpha, 0, edge_width), 0.0, 1.0),
        np.clip(tile_alpha - shifted_alpha(tile_alpha, edge_width, 0), 0.0, 1.0),
    )
    rim_light_weight = (
        np.clip(1.0 - 0.58 * tile_offset_y, 0.22, 1.0)
        * np.clip(1.0 - 0.18 * tile_offset_x, 0.72, 1.0)
    )
    rim_light_alpha = left_top_edge * 0.48 * rim_light_weight
    tile_rgb = overlay_color(tile_rgb, (1.0, 1.0, 1.0), rim_light_alpha)

    right_bottom_edge = np.maximum(
        np.clip(tile_alpha - shifted_alpha(tile_alpha, 0, -edge_width), 0.0, 1.0),
        np.clip(tile_alpha - shifted_alpha(tile_alpha, -edge_width, 0), 0.0, 1.0),
    )
    rim_dark_weight = np.clip(
        0.28 + 0.72 * (tile_offset_x + tile_offset_y) * 0.5, 0.2, 1.0
    )
    rim_dark_alpha = right_bottom_edge * 0.20 * rim_dark_weight
    tile_rgb = overlay_color(
        tile_rgb, (0.06, 0.14, 0.45), rim_dark_alpha
    )

    inner_gleam_outer = superellipse_alpha(
        x_grid, y_grid, work_size, half_size=405.0
    )
    inner_gleam_inner = superellipse_alpha(
        x_grid, y_grid, work_size, half_size=402.2
    )
    inner_gleam_ring = np.clip(
        inner_gleam_outer - inner_gleam_inner, 0.0, 1.0
    )
    inner_gleam_weight = np.clip(
        1.0 - 0.82 * (0.58 * tile_offset_x + 0.42 * tile_offset_y), 0.0, 1.0
    )
    inner_gleam_ring_alpha = inner_gleam_ring * 0.34 * inner_gleam_weight
    tile_rgb = overlay_color(
        tile_rgb, (0.95, 1.0, 1.0), inner_gleam_ring_alpha
    )

    inset_shadow_outer = superellipse_alpha(
        x_grid, y_grid, work_size, half_size=404.0
    )
    inset_shadow_ring = np.clip(tile_alpha - inset_shadow_outer, 0.0, 1.0)
    inset_shadow_weight = np.clip(
        (tile_offset_x + tile_offset_y) * 0.5 - 0.20, 0.0, 1.0
    )
    inset_shadow_alpha = inset_shadow_ring * 0.22 * inset_shadow_weight
    tile_rgb = overlay_color(
        tile_rgb, (0.06, 0.13, 0.43), inset_shadow_alpha
    )

    tile_layer = rgba_from_rgb_and_alpha(tile_rgb, tile_alpha)

    shadow_reach = max(1, round(14.0 * scale))
    shadow_radius = 20.0 * scale
    shadow_contact_shift = max(1, round(6.0 * scale))
    shadow_contact_radius = 7.0 * scale
    wide_shadow = blurred_alpha(
        shifted_alpha(tile_alpha, 0, shadow_reach), shadow_radius
    )
    contact_shadow = blurred_alpha(
        shifted_alpha(tile_alpha, 0, shadow_contact_shift),
        shadow_contact_radius,
    )

    canvas = Image.new("RGBA", (work_size, work_size), (0, 0, 0, 0))
    canvas = Image.alpha_composite(
        canvas,
        rgba_from_rgb_and_alpha(
            (0.035, 0.10, 0.31), wide_shadow * 0.24
        ),
    )
    canvas = Image.alpha_composite(
        canvas,
        rgba_from_rgb_and_alpha(
            (0.025, 0.085, 0.28), contact_shadow * 0.15
        ),
    )
    canvas = Image.alpha_composite(canvas, tile_layer)

    cloud_mask, cloud_cut_mask = build_cloud_masks(
        work_size, small_optical
    )
    cloud_alpha = mask_to_alpha(cloud_cut_mask)

    cloud_wide_shift = max(1, round(27.0 * scale))
    cloud_wide_radius = 25.0 * scale
    cloud_contact_shift = max(1, round(12.0 * scale))
    cloud_contact_radius = 9.0 * scale
    cloud_wide_shadow = (
        blurred_alpha(
            shifted_alpha(cloud_alpha, 0, cloud_wide_shift),
            cloud_wide_radius,
        )
        * 0.36
        * tile_alpha
    )
    cloud_contact_shadow = (
        blurred_alpha(
            shifted_alpha(cloud_alpha, 0, cloud_contact_shift),
            cloud_contact_radius,
        )
        * 0.27
        * tile_alpha
    )
    cloud_glow = (
        blurred_alpha(cloud_alpha, 21.0 * scale) * 0.17 * tile_alpha
    )

    canvas = Image.alpha_composite(
        canvas,
        rgba_from_rgb_and_alpha(
            (0.035, 0.11, 0.36), cloud_wide_shadow
        ),
    )
    canvas = Image.alpha_composite(
        canvas,
        rgba_from_rgb_and_alpha(
            (0.025, 0.075, 0.29), cloud_contact_shadow
        ),
    )
    canvas = Image.alpha_composite(
        canvas,
        rgba_from_rgb_and_alpha(
            (0.72, 0.95, 1.0), cloud_glow
        ),
    )

    cloud_vertical = np.clip((y_grid - 288.0) / (652.0 - 288.0), 0.0, 1.0)
    cloud_shading = smoothstep(0.0, 1.0, cloud_vertical) * 0.82
    cloud_top = np.asarray((1.0, 1.0, 1.0), dtype=np.float32)
    cloud_bottom = np.asarray((0.855, 0.953, 1.0), dtype=np.float32)
    cloud_rgb = (
        cloud_top[None, None, :] * (1.0 - cloud_shading[..., None])
        + cloud_bottom[None, None, :] * cloud_shading[..., None]
    ).astype(np.float32)

    cloud_side = np.clip((x_grid - 246.0) / (782.0 - 246.0), 0.0, 1.0)
    cloud_rgb = cloud_rgb * (1.0 - 0.025 * cloud_side[..., None])

    cloud_bottom_edge = np.clip(
        cloud_alpha
        - shifted_alpha(cloud_alpha, 0, -max(1, round(7.0 * scale))),
        0.0,
        1.0,
    )
    cloud_bottom_edge = (
        blurred_alpha(cloud_bottom_edge, 1.2 * scale)
        * cloud_alpha
        * 0.26
    )
    cloud_rgb = overlay_color(
        cloud_rgb, (0.52, 0.76, 0.97), cloud_bottom_edge
    )

    cloud_layer = rgba_from_rgb_and_alpha(cloud_rgb, cloud_alpha)
    canvas = Image.alpha_composite(canvas, cloud_layer)
    return canvas


def resize_rgba_premultiplied(image: Image.Image, target_size: int) -> Image.Image:
    pixels = np.asarray(image, dtype=np.float32) / 255.0
    alpha = pixels[..., 3].astype(np.float32)
    premultiplied = pixels[..., :3] * alpha[..., None]

    resized_premultiplied = []
    for channel in range(3):
        channel_image = Image.fromarray(
            premultiplied[..., channel].astype(np.float32), mode="F"
        )
        resized_channel = channel_image.resize(
            (target_size, target_size), Image.Resampling.LANCZOS
        )
        resized_premultiplied.append(
            np.asarray(resized_channel, dtype=np.float32)
        )

    alpha_image = Image.fromarray(alpha, mode="F")
    resized_alpha_image = alpha_image.resize(
        (target_size, target_size), Image.Resampling.LANCZOS
    )
    resized_alpha = np.clip(
        np.asarray(resized_alpha_image, dtype=np.float32), 0.0, 1.0
    )
    stacked_rgb = np.stack(resized_premultiplied, axis=-1)
    unpremultiplied = stacked_rgb / np.maximum(
        resized_alpha[..., None], 1e-6
    )
    unpremultiplied = np.clip(unpremultiplied, 0.0, 1.0)

    output = np.empty((target_size, target_size, 4), dtype=np.uint8)
    output[..., :3] = np.clip(
        unpremultiplied * 255.0 + 0.5, 0.0, 255.0
    ).astype(np.uint8)
    output[..., 3] = np.clip(
        resized_alpha * 255.0 + 0.5, 0.0, 255.0
    ).astype(np.uint8)
    return Image.fromarray(output, mode="RGBA")


def save_png(image: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, format="PNG", optimize=True)


def build_icon_assets() -> None:
    project_root = Path(__file__).resolve().parents[1]
    iconset_directory = project_root / "build" / "Icon.iconset"
    icns_path = project_root / "Resources" / "App" / "CloudOmit.icns"
    preview_path = project_root / "docs" / "images" / "icon.png"

    if iconset_directory.exists():
        shutil.rmtree(iconset_directory)
    iconset_directory.mkdir(parents=True)

    master_artwork = render_artwork(MASTER_WORK_SIZE, small_optical=False)
    small_artwork = render_artwork(SMALL_WORK_SIZE, small_optical=True)

    normal_icons = {
        "icon_32x32@2x.png": 64,
        "icon_128x128.png": 128,
        "icon_128x128@2x.png": 256,
        "icon_256x256.png": 256,
        "icon_256x256@2x.png": 512,
        "icon_512x512.png": 512,
        "icon_512x512@2x.png": 1024,
    }
    small_icons = {
        "icon_16x16.png": 16,
        "icon_16x16@2x.png": 32,
        "icon_32x32.png": 32,
    }

    for filename, pixel_size in normal_icons.items():
        resized = resize_rgba_premultiplied(master_artwork, pixel_size)
        save_png(resized, iconset_directory / filename)

    for filename, pixel_size in small_icons.items():
        resized = resize_rgba_premultiplied(small_artwork, pixel_size)
        save_png(resized, iconset_directory / filename)

    icns_path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [
            "iconutil",
            "-c",
            "icns",
            str(iconset_directory),
            "-o",
            str(icns_path),
        ],
        check=True,
    )

    preview_image = resize_rgba_premultiplied(master_artwork, 512)
    save_png(preview_image, preview_path)


if __name__ == "__main__":
    build_icon_assets()
