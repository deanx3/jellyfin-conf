#!/usr/bin/env python3
"""
Builds a folder of cleanly-named symlinks pointing into the read-only TorBox
mount, so Jellyfin sees 'The Witches (2020).mkv' instead of a scene release
string it cannot parse.

Links are RELATIVE, so they resolve identically on the host and inside the
Jellyfin container (both see .../torbox/... one level up from the link).

Safe to re-run: it adds new links, drops stale ones, leaves the rest alone.
Never writes to the mount itself.
"""
import os
import re
import sys

SRC = "/home/deanx33/media/torbox"
DST = "/home/deanx33/media/library/movies"

VIDEO_EXT = {".mkv", ".mp4", ".avi", ".m4v", ".mov", ".ts", ".wmv"}
MIN_BYTES = 50 * 1024 * 1024  # ignore samples/extras

# Tokens that mark the end of the title and start of release metadata.
JUNK = re.compile(
    r"\b(1080p|720p|2160p|4k|480p|uhd|hdr|sdr|dv|hevc|x264|x265|h\.?264|h\.?265"
    r"|web-?dl|webrip|bluray|blu-ray|bdrip|brrip|dvdrip|hdtv|remux|proper|repack"
    r"|hmax|amzn|nf|dsnp|hulu|atvp|pcok|stan|itunes|ma"
    r"|dd5?\.?1|ddp5?\.?1|dts(-hd)?|truehd|atmos|aac|ac3|eac3|flac|opus|mp3"
    r"|multi|dual|subbed|dubbed|extended|unrated|directors?\.?cut|imax)\b",
    re.I,
)
YEAR = re.compile(r"\b(19\d{2}|20\d{2})\b")


def clean(raw):
    """Turn a release string into (title, year)."""
    name = re.sub(r"[._]+", " ", raw)
    name = re.sub(r"\s+", " ", name).strip()

    year = None
    m = YEAR.search(name)          # first year wins; handles "Witches 2020 2020"
    if m:
        year = m.group(1)
        title = name[: m.start()]
    else:
        title = JUNK.split(name)[0]

    title = JUNK.split(title)[0]
    title = re.sub(r"[\(\[\-–]+\s*$", "", title).strip(" -–[](){}")
    title = re.sub(r"\s+", " ", title).strip()
    return title, year


def pick_source_name(path):
    """Release info usually lives in the filename, sometimes only the folder."""
    base = os.path.splitext(os.path.basename(path))[0]
    parent = os.path.basename(os.path.dirname(path))
    if YEAR.search(base) or len(base) > len(parent):
        return base
    return parent


def main():
    if not os.path.ismount(SRC):
        print(f"ERROR: {SRC} is not mounted - refusing to run", file=sys.stderr)
        return 1

    os.makedirs(DST, exist_ok=True)
    wanted = {}

    for root, _dirs, files in os.walk(SRC):
        for f in files:
            ext = os.path.splitext(f)[1].lower()
            if ext not in VIDEO_EXT or "sample" in f.lower():
                continue
            full = os.path.join(root, f)
            try:
                if os.path.getsize(full) < MIN_BYTES:
                    continue
            except OSError:
                continue

            title, year = clean(pick_source_name(full))
            if not title:
                continue
            link = f"{title} ({year}){ext}" if year else f"{title}{ext}"

            # de-dupe if two releases clean to the same name
            n, stem = 2, link
            while link in wanted:
                base, e = os.path.splitext(stem)
                link, n = f"{base} [{n}]{e}", n + 1
            wanted[link] = full

    made = removed = 0

    for link, target in wanted.items():
        lp = os.path.join(DST, link)
        rel = os.path.relpath(target, DST)
        if os.path.islink(lp):
            if os.readlink(lp) == rel:
                continue
            os.unlink(lp)
        elif os.path.exists(lp):
            print(f"SKIP (real file in the way): {link}")
            continue
        os.symlink(rel, lp)
        print(f"  + {link}")
        made += 1

    for existing in os.listdir(DST):
        if existing not in wanted:
            p = os.path.join(DST, existing)
            if os.path.islink(p):
                os.unlink(p)
                print(f"  - {existing}")
                removed += 1

    print(f"\n{len(wanted)} linked ({made} new, {removed} stale removed)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
