# pgColumnar, built with PGXS against a given PostgreSQL package.
#
# `postgresql` must be the exact package the target server runs, so that the
# built shared libraries match the server's major version. Nixpkgs'
# postgresqlBuildExtension handles the part PGXS cannot: it installs through
# DESTDIR and then lifts the files out of the nested /nix/store path, so the
# extension lands in its own output instead of the (read-only) server's.
{
  lib,
  postgresql,
  postgresqlBuildExtension,
  pkg-config,
  lz4,
  zstd,
  brotli,
  zlib,
  openssl,
}:

let
  pgMajor = lib.versions.major postgresql.version;

  # docs/installation.md: 15 through 18 are the supported matrix. 13, 14 and 19
  # build but are not tested, so they warn rather than fail.
  testedMajors = [
    "15"
    "16"
    "17"
    "18"
  ];
  buildableMajors = [
    "13"
    "14"
  ]
  ++ testedMajors
  ++ [ "19" ];

  # Nixpkgs' zlib.pc sets libdir to the separate `static` output and lists it
  # BEFORE sharedlibdir, so `pkg-config --libs zlib` puts libz.a on the link
  # line first and zlib gets linked statically. pgcolumnar.so is preloaded and
  # dlopened RTLD_GLOBAL, so that exports ~37 zlib symbols (inflate, deflate,
  # ...) into the postmaster's global namespace, where another extension's zlib
  # can bind to them. One output instead: libz.so and libz.a then share a
  # directory and ld prefers the shared one.
  zlibShared = zlib.override { splitStaticOutput = false; };
in

assert lib.assertMsg (lib.elem pgMajor buildableMajors)
  "pgcolumnar builds against PostgreSQL ${lib.concatStringsSep ", " buildableMajors}, not ${pgMajor}";

lib.warnIf (!lib.elem pgMajor testedMajors)
  "pgcolumnar: PostgreSQL ${pgMajor} is outside the tested matrix (${lib.concatStringsSep ", " testedMajors})"

  (postgresqlBuildExtension (finalAttrs: {
    pname = "pgcolumnar";
    version = lib.fileContents ../VERSION;

    # Only what the build and `make install` read. Keeping docs, benchmarks and
    # the logo out means editing them does not rebuild the extension.
    src = lib.fileset.toSource {
      root = ../.;
      fileset = lib.fileset.unions [
        ../Makefile
        ../VERSION
        ../LICENSE
        ../pgcolumnar.control
        ../src
        ../objstore
        (lib.fileset.fileFilter (f: f.hasExt "sql") ../.)
      ];
    };

    nativeBuildInputs = [ pkg-config ];

    # Every one of these is optional to the build; pkg-config decides. They are
    # all present here on purpose, so the package has the full codec set: lz4
    # and zstd for native chunks, zlib and brotli for Parquet pages and Iceberg
    # manifests, openssl for https in the object-store module.
    buildInputs = [
      lz4
      zstd
      brotli
      zlibShared
      openssl
    ];

    # No fetcher to bump; the source is this tree.
    enableUpdateScript = false;

    # The regression suite needs a running server, which `make installcheck`
    # cannot have inside the sandbox. Run it against an installed server
    # instead, per docs/installation.md.
    doCheck = false;

    passthru = {
      # `shared_preload_libraries` must list this, or the planner and executor
      # hooks are never installed. See docs/installation.md.
      preloadLibrary = "pgcolumnar";
    };

    meta = {
      description = "Column-oriented table access method for PostgreSQL";
      homepage = "https://github.com/commandprompt/pgcolumnar";
      license = lib.licenses.mit;
      platforms = postgresql.meta.platforms;
    };
  }))
