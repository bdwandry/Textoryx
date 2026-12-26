#!/usr/bin/env python3
"""tools/embed_wine.py — bake the Wine bundle into the app, pinned and licensed.

The owner's amendment of 2026-12-25: Wine ships inside the artifact, so a user
downloads the release and runs it with nothing to install. This tool is the
build-time half of that promise: it fetches the pinned official macOS Wine
build (the Gcenx/macOS_Wine_builds release the disabled Homebrew cask pointed
at), verifies its SHA-256 against the constant below, extracts ONLY its
`Contents/Resources/wine` tree into the app bundle's Resources, and writes the
manifest and the LGPL notice beside it.

The bundle is replaceable by the owner (LGPL): Resources/wine is one directory,
and the manifest names the exact build it carries, so a user or a future release
can swap it without rebuilding the app. The repository does not carry the
tarball — a 228 MB binary in git is buried, not baked in.

    python3 tools/embed_wine.py <app-bundle> [--tarball <local copy>]

Idempotent: an already-embedded bundle whose manifest matches the pin is left
alone; one that does not match is an error, not a silent overwrite.
"""
import hashlib
import os
import shutil
import subprocess
import sys
import tarfile

WINE_VERSION = "11.23"
WINE_URL = ("https://github.com/Gcenx/macOS_Wine_builds/releases/download/"
            + WINE_VERSION + "/wine-staging-" + WINE_VERSION + "-macos-x64.tar.xz")
WINE_SHA256 = "a0ed1eb91bdb90e255c62c4ad60521ac4b7b88bbb8759775c61d8921ef5eed63"
CACHE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "build",
                     "wine-cache")
LICENSE_TEXT = """Wine is distributed under the GNU Lesser General Public License, version 2.1
or any later version. The full text is at https://www.gnu.org/licenses/lgpl-2.1.txt
and the source of this build is at %s (release %s).

This directory is replaceable: it is the whole of the Wine bundle the bridge
helper process runs, and swapping it for another Wine build of the same ABI is
supported — the manifest beside it (wine-bridge.manifest) names what was
embedded and its SHA-256, and the bridge resolves the helper from here at
launch. The application does not link against it; it spawns it.
""" % ("https://github.com/Gcenx/macOS_Wine_builds", WINE_VERSION)


def die(msg, code=1):
    sys.stderr.write("embed_wine: %s\n" % msg)
    sys.exit(code)


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def tarball(local=None):
    """The pinned tarball: a local copy when given, else the cache, else a
    download. The pin is verified every time it is used, from any source."""
    if local:
        path = local
    else:
        os.makedirs(CACHE, exist_ok=True)
        path = os.path.join(CACHE, "wine-staging-%s-macos-x64.tar.xz" % WINE_VERSION)
        if not os.path.exists(path):
            print("embed_wine: fetching %s" % WINE_URL)
            subprocess.run(["curl", "-sL", "-o", path, WINE_URL], check=True)
    got = sha256_of(path)
    if got != WINE_SHA256:
        die("tarball sha256 %s is not the pinned %s" % (got, WINE_SHA256))
    return path


def manifest_path(app):
    return os.path.join(app, "Contents", "Resources", "wine-bridge.manifest")


def wine_dir(app):
    return os.path.join(app, "Contents", "Resources", "wine")


def ensure_embedded(app, local=None):
    """Embed (or verify) the Wine bundle in the given app bundle."""
    man = manifest_path(app)
    wd = wine_dir(app)
    if os.path.exists(man):
        want = None
        for line in open(man, encoding="utf-8"):
            if line.startswith("sha256="):
                want = line.strip().split("=", 1)[1]
        if want == WINE_SHA256 and os.path.isdir(wd):
            print("embed_wine: already embedded at the pinned build")
            return wd
        die("bundle carries a Wine manifest that is not the pinned build (%s)"
            % want)
    path = tarball(local)
    os.makedirs(wd, exist_ok=True)
    # The tarball's wine tree lives at Wine Staging.app/Contents/Resources/wine;
    # extract only that tree, stripped to its contents.
    with tarfile.open(path) as tf:
        members = [m for m in tf.getmembers()
                   if m.name.startswith("Wine Staging.app/Contents/Resources/wine/")]
        if not members:
            die("tarball carries no wine tree — the pin is wrong")
        for m in members:
            rel = m.name[len("Wine Staging.app/Contents/Resources/wine/"):]
            if not rel:
                continue
            dest = os.path.join(wd, rel)
            if m.isdir():
                os.makedirs(dest, exist_ok=True)
            elif m.issym() or m.islnk():
                # The Wine tree carries symlinks (GStreamer.framework's version
                # chain among them); they are links in the bundle too, pointing
                # where the tarball points, and a link may be created before
                # its target exists.
                if os.path.lexists(dest):
                    os.remove(dest)
                os.symlink(m.linkname, dest)
            else:
                os.makedirs(os.path.dirname(dest), exist_ok=True)
                src = tf.extractfile(m)
                with open(dest, "wb") as out:
                    shutil.copyfileobj(src, out)
                # tarfile drops the exec bits it was never asked to preserve
                mode = m.mode & 0o7777
                os.chmod(dest, mode if mode else 0o644)
    with open(man, "w", encoding="utf-8") as fh:
        fh.write("version=%s\nurl=%s\nsha256=%s\nembedded=%s\n"
                 % (WINE_VERSION, WINE_URL, WINE_SHA256,
                    subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"],
                                   capture_output=True, text=True).stdout.strip()))
    with open(os.path.join(app, "Contents", "Resources", "LICENSE.wine.txt"),
              "w", encoding="utf-8") as fh:
        fh.write(LICENSE_TEXT)
    n = sum(len(f) for _, _, f in os.walk(wd))
    print("embed_wine: embedded wine %s (%d files) into %s"
          % (WINE_VERSION, n, os.path.relpath(wd, app)))
    return wd


def main():
    if len(sys.argv) < 2:
        die("usage: embed_wine.py <app-bundle> [--tarball <local copy>]")
    app = sys.argv[1]
    local = None
    if "--tarball" in sys.argv:
        local = sys.argv[sys.argv.index("--tarball") + 1]
    if not os.path.isdir(app):
        die("no app bundle at %s" % app)
    ensure_embedded(app, local)


if __name__ == "__main__":
    main()