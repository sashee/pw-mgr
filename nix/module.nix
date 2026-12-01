# NixOS module: the password manager. The flake's `nixosModules.default`, which passes it e2ee-store at the version
# flake.lock pins:
#
#   imports = [ pw-mgr.nixosModules.default ];
#   services.pw-mgr.enable = true;
#
# The packages are built with the module's `pkgs`, so with the host's own nixpkgs. The backend and its options come
# from e2ee-store's `lib.instance`. Reaching the socket from off the host (iroh, a reverse proxy) is the host's job;
# the socket's group is what grants access (backend SPEC §3.1).
#
# Admin commands run through the `pw-mgr` wrapper as root, e.g. `sudo pw-mgr user create alice`. It
# switches to the service user itself, so SQLite's WAL files can never end up owned by root.
{ e2ee-store }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.pw-mgr;
  name = "pw-mgr";
  e2ee = e2ee-store.lib.instance { inherit config lib pkgs; };
in
{
  # No storageBackends: the vault keeps no offloadable blobs.
  options.services.pw-mgr = removeAttrs (e2ee.options { inherit name; }) [ "storageBackends" ] // {
    enable = lib.mkEnableOption "the pw-mgr password manager backend";

    webPackage = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ../web/package.nix { inherit (e2ee.packages) sdk; };
      defaultText = lib.literalExpression "pkgs.callPackage ../web/package.nix { inherit (e2ee.packages) sdk; }";
      description = "The frontend's static files, served by the backend.";
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      # Shown in passkey prompts; the app's own title.
      { services.pw-mgr.settings.rp_name = lib.mkDefault "Passwords"; }
      (e2ee.config {
        inherit name;
        inherit (cfg) package settings;
        staticDir = "${cfg.webPackage}/share/pw-mgr/web";
      })
    ]
  );
}
