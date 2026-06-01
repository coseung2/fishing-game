#!/usr/bin/env python
"""Process LTX raw PNG frames into Godot-ready sprite sheets.

This CLI intentionally delegates to process_spritesheet.py so Wan/LTX frame
postprocessing share one deterministic implementation.
"""

from __future__ import annotations

from process_spritesheet import (
    build_sheet,
    config_from_args,
    discover_images,
    evenly_sample,
    export_frames,
    godot_res_path,
    load_presets,
    main,
    nontransparent_bbox,
    parse_indices,
    prepare_frame,
    quantize_rgba,
    remove_green_screen,
    select_frame_paths,
    write_metadata,
)


__all__ = [
    "build_sheet",
    "config_from_args",
    "discover_images",
    "evenly_sample",
    "export_frames",
    "godot_res_path",
    "load_presets",
    "main",
    "nontransparent_bbox",
    "parse_indices",
    "prepare_frame",
    "quantize_rgba",
    "remove_green_screen",
    "select_frame_paths",
    "write_metadata",
]


if __name__ == "__main__":
    main()

