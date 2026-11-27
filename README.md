# UROBOROUS - TFS 10.98 + OTClientV8 + launcher

Sources of the **UROBOROUS** game server: the engine and the client with its launcher.

| Directory | What it is |
|-----------|------------|
| `client/` | OTClientV8 (`otcv8-dev-master/`), the launcher with updates (`otcv8-dev-master/launcher/`) and tool scripts: `publish-client.py`, `make-*.py`, `sync-items.py` |
| `engine/` | TFS 10.98 engine (alysonjacomin fork, release 2.0) - `src/`, `data/`, Lua logic tests (`tests/`), CMake, Dockerfile |

The repository does not contain the website, its patches or the project notes. There is no
database either: `engine/schema.sql` is the table layout only, without accounts or characters.

## Launcher - every server builds its own

The full launcher sources are in `client/otcv8-dev-master/launcher/`: `Launcher.cs` (version 1.3.2),
`FlashTheme.cs`, graphics in `Theme/`, `app.manifest`, the icon and a sample `launcher.ini` in `bin/`,
the build script `build-launcher.ps1` and `server/news.php` (the news panel on the web side).
There is no ready-made exe here - a launcher is tied to one server, so everyone builds their own:

1. set your own addresses in `Launcher.cs` (`ManifestUrl`, `NewsUrl`, `Website`, `Register`),
2. generate your own update signing key and put its public modulus into `UpdateKeys`
   (the launcher rejects a manifest without a valid signature; the private key stays with the server owner),
3. build on Windows: `build-launcher.ps1`,
4. the client files and the signed manifest are published by `client/publish-client.py`.

Details, `launcher.ini` configuration and diagnostics: `client/otcv8-dev-master/launcher/README.md`.

## What is missing and how to provide it

The repository contains no passwords and no private keys. To run your own server from it
you have to create them yourself:

| Missing file | Where to get it |
|---|---|
| `engine/config.lua` | copy `engine/config.lua.dist` and fill in the MariaDB credentials |
| `engine/key.pem` | your own RSA key for the game server: `openssl genrsa -out engine/key.pem 1024` (the Tibia protocol assumes a 128-byte block). The public key modulus (`openssl rsa -in engine/key.pem -noout -modulus`, converted from hex to a decimal number, e.g. `python3 -c "print(int('HEX', 16))"`) goes into `OTSERV_RSA` in `client/otcv8-dev-master/modules/gamelib/const.lua` - a client with a different modulus cannot log in |
| update signing key | `openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out <file>`; the public modulus goes into `UpdateKeys` in `launcher/Launcher.cs`. See `client/otcv8-dev-master/launcher/README.md` |
| `client/otcv8-dev-master/data/things/1098/Tibia.spr` | ~500 MB, above the GitHub limit (100 MB per file) - copy it manually, otherwise the client will not start. `Tibia.dat`, `items.otb` and `items.xml` are in the repository |

Left out as reproducible or belonging to a single installation:

- `client/otcv8-dev-master/*.exe`, `*.dll`, `*.lib`, `*.exp` - the client and the launcher are built on Windows
- the client copy for the launcher (`manifest.json`, its signature, the files) - created by `publish-client.py` on the web server side
- caches: `__pycache__/`, `.manager-cache.json`, `.publish-cache.json`

Left out on purpose: the website with player accounts, the description of the production
machine, the project notes and the audit reports (they stay with the owner).

## Account passwords

Accounts are stored as salted PBKDF2-SHA256 (`pbkdf2-sha256$iterations$salt$hash`), computed by
the engine (`engine/src/tools.cpp`). A website handling the accounts has to use the same format,
otherwise logging in stops working on one of the sides. Old accounts with a bare SHA-1 hash are
accepted and rewritten on the first login to the game.

## Updating the repository (for the owner)

    ./sync.sh
    git add -A && git commit -m "..." && git push

`sync.sh` copies the current state of `client/` and `engine/` from `~/tfs1098` (other trees: the
`WANT` variable, described in the script header), skips everything listed above and finally
checks that the copied trees contain no private key, no file with passwords, no session and no
database password from the server. If the check finds anything, it ends with an error - do not
commit then.
