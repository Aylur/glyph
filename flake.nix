{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs = {
    self,
    nixpkgs,
  }: let
    forAllSystems = nixpkgs.lib.genAttrs ["x86_64-linux" "aarch64-linux"];

    version = (builtins.fromJSON (builtins.readFile ./package.json)).version;
    ver = builtins.splitVersion version;
    girName = "Glyph-${builtins.elemAt ver 0}.${builtins.elemAt ver 1}";

    nativeBuildInputs = pkgs:
      with pkgs; [
        gobject-introspection
        meson
        pkg-config
        ninja
        vala
        python3
      ];
  in {
    packages = forAllSystems (system: let
      pkgs = nixpkgs.legacyPackages.${system};

      docgen = pkgs.gi-docgen.overrideAttrs {
        patches = [./nix/gi-docgen.patch];
      };

      docgenConfig = (pkgs.formats.toml {}).generate "glyph" {
        library = {
          inherit version;
          description = "A TUI toolkit for the GObject ecosystem";
          authors = "Aylur";
          license = "LGPL-2.1-or-later";
          dependencies = ["GObject-2.0"];
        };

        extra.urlmap_file = "urlmap.js";
        dependencies."GObject-2.0" = {
          name = "GObject";
          description = "The base type system library";
          docs_url = "https://docs.gtk.org/gobject/";
        };
      };

      urlmap = pkgs.writeText "urlmap" ''
        baseURLs = ${builtins.toJSON [
          ["GLib" "https://docs.gtk.org/glib/"]
          ["GObject" "https://docs.gtk.org/gobject/"]
        ]}
      '';
    in {
      default = pkgs.stdenv.mkDerivation {
        pname = "glyph";
        inherit version;
        src = ./.;
        outputs = ["out" "dev" "doc"];
        nativeBuildInputs = nativeBuildInputs pkgs;
        buildInputs = [pkgs.libunibreak];
        propagatedBuildInputs = [pkgs.glib];

        postInstall = ''
          cat ${urlmap} > urlmap.js
          ${docgen}/bin/gi-docgen generate --config ${docgenConfig} glyph/${girName}.gir
          mkdir -p $out/share/doc/glyph
          mv ${girName}/* $out/share/doc/glyph
        '';

        meta.license = pkgs.lib.licenses.lgpl21Plus;
      };
    });

    devShells = forAllSystems (system: let
      pkgs = nixpkgs.legacyPackages.${system};
    in {
      default = pkgs.mkShell {
        packages =
          (nativeBuildInputs pkgs)
          ++ (with pkgs; [
            glib
            libunibreak
            gjs
            (python3.withPackages (ps: [ps.pygobject3]))
          ]);
      };
    });
  };
}
