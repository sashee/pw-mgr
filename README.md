# pw-mgr

A web-based password manager with end-to-end encryption.

- [e2ee-store](https://github.com/sashee/e2ee-store) is everything that isn't specific to this app: the Rust
  backend (passkey users and git-like per-user storage), the browser SDK (keys, encryption, saving, recovery,
  cleanup), and the NixOS module. It is this flake's `e2ee-store` input, pinned in `flake.lock`.
- `web/` is the password manager, written in plain JavaScript and run entirely in the browser, on the SDK. See
  `web/SPEC.md`.

## Development

This repository is a flake. Its inputs, nixpkgs, e2ee-store and iroh-pipe (both following its nixpkgs), are locked in
`flake.lock`, for this repository's own builds and checks only: hosts override nixpkgs with `follows`. A nightly
workflow (`update-flake.yml`) moves nixpkgs to the newest commit of the stable release it tracks, or to the next stable
release once that is tagged, and the other inputs to their newest commits, commits that, and pushes that same commit
to `main` if every check passes.

```sh
nix develop              # the dev shell: node, Python with Playwright and pykeepass, Chromium, socat
make check               # every flake check in the Nix sandbox (what CI runs)
make package             # result/ = the backend, result-1/ = the frontend's static files
```

`nix build -L .#checks.<system>.<name>` runs one check: `web-unit`, `e2e-flows`, `e2e-settings`, `e2e-safety`,
`e2e-locking`, `e2e-import-kdbx`, `e2e-explorer`, `vm` (e2ee-store's instance test, on the `pw-mgr` instance), and
e2ee-store's own as `e2ee-store-<name>` (`backend`, whose build runs the Rust suite, `sdk`, `sdk-unit`, `browser`,
`vm`, `vm-s3`), built with this flake's nixpkgs. e2ee-store's lint stays in its own repository. The flake only sees
files git knows about: `git add` a new file before building.

CI runs every check on both systems, `x86_64-linux` and `aarch64-linux`, each on its own runner (aarch64's VM tests
emulated, without KVM). A pull request from the repository's owner that passes is merged (rebased) automatically,
unless it is a draft.

For development, the Makefile enters the dev shell by itself. Nix builds the backend and
the SDK into `data/` (`make deps`, which every target below runs), and `web/public/sdk` links to the SDK:

```sh
make test                # frontend unit tests
make e2e                 # the browser tests
make run                 # backend on ./data/backend.sock, reachable at http://localhost:8080 via socat
make user NAME=alice     # create a user; open http://localhost:8080/#setup=<token>
make setup-token NAME=alice   # a new setup link for an existing user (e.g. another device)
```

Local settings are in `config.toml` (backend SPEC §10).

To work on e2ee-store at the same time, use a checkout of it instead of the pinned builds: `make -C ../e2ee-store
build`, then e.g. `make run BACKEND=../e2ee-store/backend/target/debug/backend SDK=../e2ee-store/sdk/src`. The
checks take it with `--override-input e2ee-store ../e2ee-store`, e.g. `nix flake check --override-input e2ee-store
../e2ee-store`.

To use the phone through the Android app (sashee/iroh-webview-app), run `make iroh` next to `make run`. It
exposes `./data/backend.sock` over iroh with a persistent identity (`./data/iroh-secret`) and prints the ticket
to paste into the app. The tunnel is [iroh-pipe](https://github.com/sashee/iroh-pipe)'s `iroh-pipe-listen-unix`. The app has no address bar, so paste the setup token on the app's start screen.

## Deployment

The NixOS module is the flake's `nixosModules.default` (`nix/module.nix`), with the backend from the e2ee-store
version `flake.lock` pins. Its packages are built with the module's `pkgs`, so with the host's own nixpkgs:

```nix
# The host's flake
inputs.pw-mgr = {
  url = "github:sashee/pw-mgr";
  inputs.nixpkgs.follows = "nixpkgs";
};

# The host's configuration
imports = [ pw-mgr.nixosModules.default ];
services.pw-mgr.enable = true;
services.pw-mgr.settings.public_hosts = [ "pw.example.com" ];   # optional; backend SPEC §10
```

The backend listens on `/run/pw-mgr/backend.sock`. Only members of the `pw-mgr` group can connect, so whatever
exposes it (`iroh-pipe-listen-unix`, a reverse proxy) joins that group. The data is in `/var/lib/pw-mgr`. Run admin
commands as root through the wrapper, which switches to the service user: `sudo pw-mgr user create alice`.

A host repository runs every check with its own nixpkgs: with the input following it (above),
`pw-mgr.checks.<system>` are built with it, e2ee-store's included, as e2ee-store's input follows this flake's
nixpkgs. They are pw-mgr's (`vm`, `web-unit`, `e2e-*`) and e2ee-store's (`e2ee-store-*`), one derivation each. Like
e2ee-store's, they verify the program on its own, the VM tests on a minimal machine, and take no configuration.

## PoC status

Done:
- the whole backend (e2ee-store's)
- the frontend:
  - setup link, then passkey with PRF, recovery key and vault
  - entries with search, copy buttons and a password generator
  - each entry's earlier versions (up to 10), to look at and restore
  - the vault's earlier versions, kept as `vault@<revision>` files (up to 19)
  - lock and unlock, also after 15 minutes without input; a second device joining with the recovery key
  - KeePass import: `.kdbx` 3.1 and 4.x, with a password, a key file or both, decrypted in the browser
  - Settings:
    - passkeys: add, set up, delete
    - add device (setup link)
    - replace the recovery key
    - cleanup with a report, also run automatically once a day
    - a read-only explorer of the files as they are stored
  - rollback warning
  - "changed on another device" notice

Not yet (`web/SPEC.md` §13): other imports (Bitwarden, CSV) and export, a "recently deleted" view built on the
vault's earlier versions, master key rotation, TOTP, attachments, folders or tags, and an offline read-only cache.
