# Plain-Nix entry point, usable from a channel-based NixOS configuration:
#
#   let
#     pgcolumnar = import /path/to/pgcolumnar/nix {
#       inherit pkgs;
#       postgresql = pkgs.postgresql_18;
#     };
#   in {
#     services.postgresql = {
#       package = pkgs.postgresql_18.withPackages (p: [ pgcolumnar ]);
#       settings.shared_preload_libraries = "pgcolumnar";
#     };
#   }
#
# `postgresql` must be the same package the server runs.
#
# callPackage comes from the PostgreSQL package's own scope, which is what
# supplies postgresqlBuildExtension and pins `postgresql` to that exact server.
{
  pkgs ? import <nixpkgs> { },
  postgresql ? pkgs.postgresql_18,
}:

postgresql.pkgs.callPackage ./pgcolumnar.nix { }
