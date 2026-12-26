#!/usr/bin/env python3
"""The two hub steps after scripts/hf_upload_release.py (patch 0182; one-off scripts before).

  py scripts\\hf_tag_release.py --oid OID    # name the upload: hub tag, check, data revision into the card
  py scripts\\hf_tag_release.py --card       # the card to the hub as its README, read back

--oid OID, the "hub oid" that hf_upload_release.py --execute printed. The release is the card's
top entry. Stops unless OID is the hub's newest commit; creates the tag vX.Y.Z on it, without a
message (an annotated tag's ref names the tag object, not the commit; patch 0118); checks that the
tag resolves to OID and that a file read at the tag has the manifest's sha256; and only then writes
OID over the entry's <fill>. Run again after an interruption it goes on where it stopped.

--card pushes docs/hf_dataset_card.md, after the card's commit. No data file changes and the tag
stays on the data commit. It stops on a card with a <fill>, prints the lines of the hub's card that
this one lacks (a release changes a few), and compares the two after the push.

Auth: the cached HF token (or HF_TOKEN). Run from the repo root.
"""
import argparse
import csv
import difflib
import hashlib
import re
import sys
from pathlib import Path

REPO, KIND = "impex-machina/trade-elasticities", "dataset"
CARD, MANIFEST = Path("docs/hf_dataset_card.md"), Path("data/manifest.csv")
ENTRY = re.compile(r"^> \*\*(v\d+\.\d+\.\d+) \(\d{4}-\d{2}-\d{2}\)\.\*\*", re.M)
FILL = "Data revision: `<fill>`"


def stop(msg):
    print("STOPPED:", msg)
    sys.exit(1)


def top_entry(card):
    m = list(ENTRY.finditer(card))
    if len(m) < 2:
        stop("docs/hf_dataset_card.md has no release entries: run from the repo root")
    return m[0].group(1), card[m[0].start():m[1].start()]


def name_upload(oid):
    from huggingface_hub import HfApi, hf_hub_download
    if not re.fullmatch(r"[0-9a-f]{40}", oid):
        stop("--oid takes the 40 characters after 'hub oid:' in the upload's output")
    card = CARD.read_text(encoding="utf-8")
    tag, entry = top_entry(card)
    if FILL not in entry and f"`{oid}`" not in entry:
        stop(f"the card's {tag} entry already has another data revision")
    with open(MANIFEST, newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    if not all(f"/resolve/{tag}/" in r["hf_url"] for r in rows):
        stop(f"data/manifest.csv does not name {tag} throughout: run scripts/pin_manifest_revision.R first")
    api = HfApi()
    tags = {t.name for t in api.list_repo_refs(REPO, repo_type=KIND).tags}
    if tag not in tags:
        head = api.dataset_info(REPO).sha
        if head != oid:
            stop(f"the hub's newest commit is {head}, not {oid}")
        api.create_tag(REPO, tag=tag, revision=oid, repo_type=KIND)
        print(f"tag {tag} created on {oid}")
    at = api.dataset_info(REPO, revision=tag).sha
    if at != oid:
        stop(f"{tag} resolves to {at}, not {oid}")
    r = min(rows, key=lambda x: int(x["size_bytes"]))
    p = hf_hub_download(REPO, r["hf_url"].split(f"/resolve/{tag}/")[1], repo_type=KIND, revision=tag)
    if hashlib.sha256(Path(p).read_bytes()).hexdigest() != r["sha256"].lower():
        stop(f"{r['local_path']} at {tag} is not the manifest's file")
    print(f"{tag} resolves to {oid}; {Path(r['local_path']).name} read at the tag matches the manifest")
    if FILL in entry:
        with open(CARD, encoding="utf-8", newline="") as f:      # newline="": the file's line ends stay as they are
            text = f.read()
        with open(CARD, "w", encoding="utf-8", newline="") as f:
            f.write(text.replace(FILL, f"Data revision: `{oid}`", 1))
        print(f"data revision written into the card's {tag} entry")


def push_card():
    from huggingface_hub import HfApi, hf_hub_download

    def on_hub():
        return Path(hf_hub_download(REPO, "README.md", repo_type=KIND, force_download=True)).read_text(encoding="utf-8")
    card = CARD.read_text(encoding="utf-8")
    tag, entry = top_entry(card)
    if "`<fill>`" in card:
        stop("the card still has a <fill>: run --oid first")
    diff = [d for d in difflib.unified_diff(on_hub().splitlines(), card.splitlines(), lineterm="", n=0) if not d.startswith(("---", "+++", "@@"))]
    cut = [d for d in diff if d.startswith("-")]
    print(f"against the card on the hub: +{len(diff) - len(cut)} / -{len(cut)} lines")
    for d in cut[:12]:
        print("  " + d[:150])
    if diff:
        info = HfApi().upload_file(path_or_fileobj=card.encode("utf-8"), path_in_repo="README.md", repo_id=REPO, repo_type=KIND, commit_message=f"docs: card -- {tag}")
        print("pushed:", getattr(info, "commit_url", info))
    same = on_hub() == card
    print("hub card identical to the repo's:", same)
    if not same:
        sys.exit(1)


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--oid", help="the upload's hub commit")
    g.add_argument("--card", action="store_true", help="push the card")
    a = ap.parse_args()
    push_card() if a.card else name_upload(a.oid)
