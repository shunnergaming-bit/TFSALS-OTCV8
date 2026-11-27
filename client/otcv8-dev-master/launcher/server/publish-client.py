#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
publish-client.py - przygotowuje pliki klienta OTCv8 do pobrania przez launcher.

Uruchamiac NA VPS (python3, bez dodatkowych bibliotek):

    python3 ~/tfs1098/client/publish-client.py

Co robi:
  1. bierze z katalogu roboczego klienta (SRC) tylko pliki potrzebne graczowi
     (bez .pdb, .lib, .exp, src/, vc16/, android_libs.7z itd.),
  2. kopiuje zmienione pliki do katalogu serwowanego przez Apache (DST/files/),
  3. dla plikow, ktore da sie sensownie skompresowac, tworzy obok <plik>.gz,
  4. usuwa z DST pliki, ktorych juz nie ma w SRC,
  5. zapisuje DST/manifest.json (sciezka, rozmiar, SHA-256) - to z niego korzysta launcher,
  6. podpisuje manifest (DST/manifest.json.sig) - launcher sprawdza podpis wkompilowanym
     kluczem publicznym, wiec sama podmiana plikow na serwerze nie wystarczy, zeby
     podsunac graczom obcy kod,
  7. kopiuje SRC/launcher/server/news.php do DST/news.php (aktualnosci i linki dla launchera).

Manifest jest wtedy pod: https://<domena>/client/manifest.json
"""

import argparse
import gzip
import hashlib
import json
import os
import shutil
import stat
import subprocess
import sys
import time

# --------------------------------------------------------------------------
# Domyslna konfiguracja (mozna nadpisac argumentami)
# --------------------------------------------------------------------------
HOME = os.path.expanduser("~")
DEFAULT_SRC = os.path.join(HOME, "tfs1098", "client", "otcv8-dev-master")
DEFAULT_DST = os.path.join(HOME, "tfs1098", "myaac", "client")
# Klucz prywatny, ktorym podpisywany jest manifest. Lezy poza katalogiem projektu i poza
# katalogiem strony: proces WWW go nie czyta, a sync.sh nie ma jak zabrac go do repozytorium.
# Launcher ma wkompilowany klucz publiczny (UpdateKeys w Launcher.cs) i bez poprawnego
# podpisu niczego nie pobierze. UTRATA KLUCZA = gracze musza recznie pobrac nowy launcher.
DEFAULT_SIGN_KEY = os.path.join(HOME, ".config", "tfs1098", "update-signing-key.pem")

# Co trafia do gracza. Katalogi biore w calosci (poza wykluczeniami nizej).
INCLUDE_DIRS = ["data", "modules", "mods", "layouts"]
INCLUDE_FILES = [
    "init.lua",
    "otclient_dx.exe",
    "otclient_gl.exe",
    "d3dcompiler_47.dll",
    "libEGL.dll",
    "libGLESv2.dll",
    "VCRUNTIME140.dll",     # klient jest 32-bitowy i importuje ten DLL - gracz nie musi instalowac VC++ Redist
    "OTCv8Launcher.exe",      # launcher aktualizuje tez sam siebie
]

# Warianty klienta do wyboru w launcherze - trafiaja do manifestu jako "clients"
# (tylko te, ktorych exe faktycznie jest w SRC). Kolejnosc = kolejnosc na liscie.
CLIENTS = [
    ("DirectX", "otclient_dx.exe"),
    ("OpenGL", "otclient_gl.exe"),
]

# Endpoint z aktualnosciami dla launchera - zrodlo w katalogu launchera, kopia obok manifestu
NEWS_PHP = os.path.join("launcher", "server", "news.php")

# Katalogi usuwane z manifestu (gdyby ktos wrzucil je do data/ czy modules/)
EXCLUDE_DIR_NAMES = {".git", ".github", "__pycache__"}

# Rozszerzenia, ktore nigdy nie ida do gracza
EXCLUDE_SUFFIXES = (
    ".pdb", ".lib", ".exp", ".ilk", ".obj", ".log", ".lnk", ".7z", ".zip",
    ".tmp", ".bak", ".orig", ".rej", ".swp", ".gz",
)
EXCLUDE_FILE_NAMES = {
    "thumbs.db", ".ds_store", "config.otml", ".launcher-cache", "launcher.ini",
}

# Pliki juz skompresowane - nie ma sensu robic .gz
NO_GZIP_SUFFIXES = (".png", ".jpg", ".jpeg", ".ogg", ".mp3", ".webp", ".gif", ".zip", ".7z", ".gz")
GZIP_MIN_SIZE = 4096          # ponizej tego .gz nic nie daje
GZIP_MIN_RATIO = 0.95         # .gz musi byc mniejszy niz 95% oryginalu

HTACCESS = """# generowane przez publish-client.py - nie edytowac recznie
# W tym katalogu: manifest.json + files/ (pliki klienta) + news.php (aktualnosci dla launchera)
Options -Indexes
# ZnoteX przepisuje nieistniejace sciezki na characterprofile.php - tutaj tego nie chcemy
<IfModule mod_rewrite.c>
RewriteEngine Off
</IfModule>
# .gz ma byc oddany doslownie (launcher sam rozpakowuje), a nie jako Content-Encoding
<IfModule mod_mime.c>
RemoveEncoding .gz
AddType application/octet-stream .gz .exe .dll .spr .dat .otb
</IfModule>
# pliki robocze publikacji (.publish-cache.json) nie sa dla swiata
<FilesMatch "^\\.">
	Require all denied
</FilesMatch>
"""


def sign_manifest(manifest_path, sig_path, key_path):
    """Podpis RSA-SHA256 (PKCS#1 v1.5) dokladnych bajtow manifestu, zapisany jako base64."""
    import base64
    raw = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key_path, manifest_path],
                         check=True, capture_output=True).stdout
    with open(sig_path, "w", encoding="ascii") as f:
        f.write(base64.b64encode(raw).decode("ascii") + "\n")
    os.chmod(sig_path, 0o644)


def sha256_file(path, buf_size=1 << 20):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            b = f.read(buf_size)
            if not b:
                break
            h.update(b)
    return h.hexdigest()


def load_cache(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return {}


def save_cache(path, cache):
    try:
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(cache, f)
        os.replace(tmp, path)
    except Exception as e:
        print("  (nie udalo sie zapisac cache: %s)" % e)


def collect_sources(src):
    """Zwraca posortowana liste sciezek wzglednych (separator '/')."""
    out = []

    for name in INCLUDE_FILES:
        p = os.path.join(src, name)
        if os.path.isfile(p):
            out.append(name)

    for d in INCLUDE_DIRS:
        base = os.path.join(src, d)
        if not os.path.isdir(base):
            continue
        for root, dirs, files in os.walk(base):
            dirs[:] = [x for x in dirs if x not in EXCLUDE_DIR_NAMES and not x.startswith(".")]
            for fn in files:
                low = fn.lower()
                if low in EXCLUDE_FILE_NAMES or low.endswith(EXCLUDE_SUFFIXES) or fn.startswith("."):
                    continue
                full = os.path.join(root, fn)
                if not os.path.isfile(full) or os.path.islink(full):
                    continue
                rel = os.path.relpath(full, src).replace(os.sep, "/")
                out.append(rel)

    return sorted(set(out))


def should_gzip(rel, size):
    if size < GZIP_MIN_SIZE:
        return False
    return not rel.lower().endswith(NO_GZIP_SUFFIXES)


def main():
    ap = argparse.ArgumentParser(description="Publikuje pliki klienta OTCv8 dla launchera.")
    ap.add_argument("--src", default=DEFAULT_SRC, help="katalog roboczy klienta (domyslnie %s)" % DEFAULT_SRC)
    ap.add_argument("--dst", default=DEFAULT_DST, help="katalog serwowany przez Apache (domyslnie %s)" % DEFAULT_DST)
    ap.add_argument("--base-url", default="files/", help="base_url w manifescie (domyslnie 'files/')")
    ap.add_argument("--exe", default="otclient_dx.exe", help="plik uruchamiany przez launcher")
    ap.add_argument("--no-gzip", action="store_true", help="nie tworz plikow .gz")
    ap.add_argument("--no-delete", action="store_true", help="nie usuwaj z DST plikow spoza SRC")
    ap.add_argument("--keep-extra", action="store_true",
                    help="manifest NIE bedzie kazal klientom kasowac plikow spoza manifestu")
    ap.add_argument("--dry-run", action="store_true", help="tylko pokaz, co by zrobil")
    ap.add_argument("--sign-key", default=DEFAULT_SIGN_KEY,
                    help="klucz prywatny RSA do podpisu manifestu (domyslnie %s)" % DEFAULT_SIGN_KEY)
    ap.add_argument("--no-sign", action="store_true",
                    help="nie podpisuj manifestu (launcher z weryfikacja podpisu takiego NIE przyjmie)")
    args = ap.parse_args()

    src = os.path.abspath(args.src)
    dst = os.path.abspath(args.dst)
    files_dir = os.path.join(dst, "files")

    if not os.path.isdir(src):
        sys.exit("Nie ma katalogu zrodlowego: %s" % src)

    print("SRC: %s" % src)
    print("DST: %s" % dst)

    rels = collect_sources(src)
    if not rels:
        sys.exit("Nie znalazlem zadnych plikow do opublikowania - sprawdz SRC.")

    cache_path = os.path.join(dst, ".publish-cache.json")
    cache = load_cache(cache_path)   # takze w dry-run - inaczej raport klamie, ze wszystko sie zmienilo

    if not args.dry_run:
        os.makedirs(files_dir, exist_ok=True)

    entries = []
    n_new = n_upd = n_same = 0
    total_size = 0
    t0 = time.time()

    for rel in rels:
        s = os.path.join(src, rel.replace("/", os.sep))
        try:
            st = os.stat(s)
        except OSError:
            continue
        size, mtime = st.st_size, st.st_mtime_ns
        total_size += size

        # suma kontrolna zrodla (z cache, jesli rozmiar i mtime bez zmian)
        c = cache.get(rel)
        if c and c.get("size") == size and c.get("mtime") == mtime and c.get("sha"):
            sha = c["sha"]
        else:
            sha = sha256_file(s)

        d = os.path.join(files_dir, rel.replace("/", os.sep))
        published = c.get("published") if c else None
        need_copy = published != sha or not os.path.isfile(d) or os.path.getsize(d) != size

        gz_size = 0
        want_gz = (not args.no_gzip) and should_gzip(rel, size)

        if need_copy:
            if os.path.isfile(d):
                n_upd += 1
                what = "aktualizacja"
            else:
                n_new += 1
                what = "nowy"
            print("  %-12s %s (%.1f MB)" % (what, rel, size / 1048576.0))
            if not args.dry_run:
                os.makedirs(os.path.dirname(d), exist_ok=True)
                tmp = d + ".part"
                shutil.copy2(s, tmp)
                os.replace(tmp, d)
                os.chmod(d, 0o644)
        else:
            n_same += 1

        if not args.dry_run:
            gz = d + ".gz"
            if want_gz:
                if need_copy or not os.path.isfile(gz):
                    tmp = gz + ".part"
                    with open(d, "rb") as fi, gzip.open(tmp, "wb", compresslevel=6) as fo:
                        shutil.copyfileobj(fi, fo, 1 << 20)
                    gz_size = os.path.getsize(tmp)
                    if gz_size < size * GZIP_MIN_RATIO:
                        os.replace(tmp, gz)
                        os.chmod(gz, 0o644)
                    else:                       # kompresja nic nie dala
                        os.remove(tmp)
                        if os.path.isfile(gz):
                            os.remove(gz)
                        gz_size = 0
                else:
                    gz_size = os.path.getsize(gz)
            elif os.path.isfile(gz):
                os.remove(gz)

        entries.append({
            "path": rel,
            "size": size,
            "sha256": sha,
            "gz": bool(gz_size),
            "gzsize": gz_size,
        })

        cache[rel] = {"size": size, "mtime": mtime, "sha": sha, "published": sha}

    # --- usuwanie z DST tego, czego nie ma juz w SRC ---
    removed = 0
    if not args.dry_run and not args.no_delete and os.path.isdir(files_dir):
        keep = set(rels)
        for root, dirs, files in os.walk(files_dir, topdown=False):
            for fn in files:
                full = os.path.join(root, fn)
                rel = os.path.relpath(full, files_dir).replace(os.sep, "/")
                base = rel[:-3] if rel.endswith(".gz") else rel
                if base in keep and (not rel.endswith(".part")):
                    continue
                try:
                    os.remove(full)
                    removed += 1
                    print("  usuniete    %s" % rel)
                except OSError:
                    pass
            try:
                if not os.listdir(root) and root != files_dir:
                    os.rmdir(root)
            except OSError:
                pass
        for rel in list(cache.keys()):
            if rel not in keep:
                del cache[rel]

    present = set(e["path"] for e in entries)
    manifest = {
        "version": int(time.time()),
        "generated": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "base_url": args.base_url,
        "exe": args.exe,
        "delete_extra": not args.keep_extra,
        "managed_dirs": INCLUDE_DIRS,
        "clients": [{"name": name, "exe": exe} for name, exe in CLIENTS if exe in present],
        "files": entries,
    }

    if args.dry_run:
        print("\n[dry-run] %d plikow, razem %.1f MB - nic nie zapisano." % (len(entries), total_size / 1048576.0))
        return

    # katalogi musza byc wchodzalne dla www-data w kontenerze
    for root, dirs, files in os.walk(dst):
        try:
            os.chmod(root, 0o755)
        except OSError:
            pass

    with open(os.path.join(dst, ".htaccess"), "w", encoding="utf-8") as f:
        f.write(HTACCESS)
    os.chmod(os.path.join(dst, ".htaccess"), 0o644)

    # news.php - aktualnosci/linki dla launchera; zrodlo trzymamy razem z launcherem
    news_src = os.path.join(src, NEWS_PHP)
    news_dst = os.path.join(dst, "news.php")
    if os.path.isfile(news_src):
        if not os.path.isfile(news_dst) or sha256_file(news_src) != sha256_file(news_dst):
            shutil.copyfile(news_src, news_dst + ".part")
            os.replace(news_dst + ".part", news_dst)
            os.chmod(news_dst, 0o644)
            print("  news.php    zaktualizowany")
    elif not os.path.isfile(news_dst):
        print("  (brak %s - launcher nie pokaze aktualnosci)" % news_src)

    mtmp = os.path.join(dst, "manifest.json.tmp")
    with open(mtmp, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=1)
    os.chmod(mtmp, 0o644)

    # Podpis liczony z pliku tymczasowego, zanim cokolwiek zostanie podmienione: nieudany
    # podpis zostawia na serwerze poprzedni, spojny komplet manifest + podpis.
    sig_path = os.path.join(dst, "manifest.json.sig")
    if args.no_sign:
        if os.path.isfile(sig_path):
            os.remove(sig_path)
        print("  UWAGA: manifest bez podpisu (--no-sign)")
    else:
        if not os.path.isfile(args.sign_key):
            os.remove(mtmp)
            sys.exit("Brak klucza podpisu: %s\n"
                     "Nowy klucz: openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out <plik>\n"
                     "(jego czesc publiczna musi trafic do UpdateKeys w launcher/Launcher.cs),\n"
                     "albo --no-sign dla serwera bez podpisywania." % args.sign_key)
        sign_manifest(mtmp, sig_path + ".tmp", args.sign_key)

    os.replace(mtmp, os.path.join(dst, "manifest.json"))
    if not args.no_sign:
        os.replace(sig_path + ".tmp", sig_path)

    save_cache(cache_path, cache)
    try:
        os.chmod(cache_path, 0o600)
    except OSError:
        pass

    print("\nGotowe w %.1f s" % (time.time() - t0))
    print("  plikow w manifescie: %d (%.1f MB)" % (len(entries), total_size / 1048576.0))
    print("  nowych: %d, zaktualizowanych: %d, bez zmian: %d, usunietych: %d"
          % (n_new, n_upd, n_same, removed))
    print("  wersja manifestu: %d" % manifest["version"])


if __name__ == "__main__":
    main()
