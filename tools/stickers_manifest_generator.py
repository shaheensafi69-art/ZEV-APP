#!/usr/bin/env python3
"""
ZEV Dynamic Sticker Manifest Generator & Cloudflare R2 Sync Tool.

Usage:
    python3 tools/stickers_manifest_generator.py [--cdn-url https://media.zevapp.com/stickers]

This script:
1. Discovers all sticker pack folders under `assets/stikers/` (e.g. FunkyGoose, HotCherry, SweetyStrawberry).
2. Generates a production-ready `stickers_manifest.json` for Cloudflare R2 / CDN.
3. Verifies `pubspec.yaml` contains all necessary asset paths.
4. Allows releasing new live sticker packs with ZERO app updates!
"""

import os
import sys
import json
import re
import argparse

DEFAULT_CDN = "https://media.zevapp.com/stickers"

def format_title(name: str) -> str:
    s = re.sub(r'([a-z])([A-Z])', r'\1 \2', name)
    return s.replace('_', ' ').replace('-', ' ').strip()

def detect_emoji(name: str) -> str:
    lower = name.lower()
    if 'goose' in lower or 'duck' in lower or 'bird' in lower:
        return '🪿'
    if 'cherry' in lower:
        return '🍒'
    if 'strawberry' in lower or 'berry' in lower:
        return '🍓'
    if 'cat' in lower or 'kitten' in lower:
        return '🐱'
    if 'dog' in lower or 'puppy' in lower:
        return '🐶'
    if 'bear' in lower:
        return '🐻'
    if 'fire' in lower or 'flame' in lower:
        return '🔥'
    if 'love' in lower or 'heart' in lower:
        return '❤️'
    if 'cool' in lower or 'meme' in lower:
        return '😎'
    if 'fun' in lower or 'party' in lower:
        return '🎉'
    return '✨'

def main():
    parser = argparse.ArgumentParser(description="ZEV Dynamic Sticker Manifest Generator")
    parser.add_argument("--cdn-url", default=DEFAULT_CDN, help="Base CDN URL for stickers on Cloudflare R2")
    parser.add_argument("--output", default="assets/stikers/stickers_manifest.json", help="Output path for manifest")
    args = parser.parse_args()

    base_dir = "assets/stikers"
    if not os.path.exists(base_dir):
        print(f"Error: Directory '{base_dir}' does not exist.")
        sys.exit(1)

    cdn_base = args.cdn_url.rstrip("/")

    packs = []
    subfolders = sorted([f for f in os.listdir(base_dir) if os.path.isdir(os.path.join(base_dir, f)) and not f.startswith(".")])

    print(f"📦 Found {len(subfolders)} sticker pack folder(s) in {base_dir}: {subfolders}")

    for folder in subfolders:
        folder_path = os.path.join(base_dir, folder)
        files = sorted([
            f for f in os.listdir(folder_path)
            if not f.startswith(".") and f.lower().endswith((".tgs", ".json", ".webp", ".png"))
        ])

        if not files:
            continue

        pack_title = format_title(folder)
        icon_emoji = detect_emoji(folder)
        first_file = files[0]

        stickers = []
        for i, file_name in enumerate(files):
            name_no_ext = os.path.splitext(file_name)[0]
            clean_name = format_title(name_no_ext)
            sticker_id = f"{folder}_{name_no_ext}"
            file_url = f"{cdn_base}/{folder}/{file_name}"

            stickers.append({
                "id": sticker_id,
                "name": clean_name,
                "emoji": icon_emoji,
                "url": file_url,
                "localAsset": f"assets/stikers/{folder}/{file_name}",
                "isAnimated": True
            })

        packs.append({
            "id": folder,
            "title": pack_title,
            "iconEmoji": icon_emoji,
            "isAnimated": True,
            "stickersCount": len(stickers),
            "stickers": stickers
        })

        print(f"  ✨ Pack: '{pack_title}' ({folder}) -> {len(stickers)} animated stickers (Icon: {icon_emoji})")

    manifest = {
        "version": 1,
        "generatedAt": "2026-11-30T00:00:00Z",
        "cdnBase": cdn_base,
        "totalPacks": len(packs),
        "totalStickers": sum(p["stickersCount"] for p in packs),
        "packs": packs
    }

    os.makedirs(os.path.dirname(args.output), exist_ok=True)
    with open(args.output, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2, ensure_ascii=False)

    print(f"\n✅ Successfully generated manifest at: {args.output}")
    print(f"📊 Summary: {len(packs)} packs, {manifest['totalStickers']} total live animated stickers.")

    # Check pubspec.yaml
    pubspec_path = "pubspec.yaml"
    if os.path.exists(pubspec_path):
        with open(pubspec_path, "r", encoding="utf-8") as f:
            pubspec = f.read()

        missing_entries = []
        for folder in subfolders:
            expected = f"- assets/stikers/{folder}/"
            if expected not in pubspec:
                missing_entries.append(expected)

        if missing_entries:
            print(f"\n⚠️ Notice: Some folders are not yet in pubspec.yaml:")
            for m in missing_entries:
                print(f"  {m}")
        else:
            print("\n✅ All sticker pack folders are properly registered in pubspec.yaml.")

if __name__ == "__main__":
    main()
