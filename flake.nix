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
    apiVersion = "${builtins.elemAt ver 0}.${builtins.elemAt ver 1}";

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

      docgenConfig = description: (pkgs.formats.toml {}).generate "glyph" {
        library = {
          inherit version description;
          authors = "Aylur";
          license = "LGPL-2.1-or-later";
          browse_url = "https://github.com/Aylur/glyph";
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
          ["Glyph" "https://glyph.aylur.dev/"]
        ]}
      '';
    in {
      default = pkgs.stdenv.mkDerivation {
        pname = "glyph";
        inherit version;
        src = ./.;
        outputs = ["out" "dev" "doc"];
        nativeBuildInputs = nativeBuildInputs pkgs;
        buildInputs = [pkgs.libunibreak pkgs.md4c pkgs.tree-sitter];
        propagatedBuildInputs = [pkgs.glib];

        postInstall = ''
          cat ${urlmap} > urlmap.js
          mkdir -p $out/share/doc
          ${docgen}/bin/gi-docgen generate \
            --config ${docgenConfig "A TUI toolkit for the GObject ecosystem"} \
            glyph/Glyph-${apiVersion}.gir
          mv Glyph-${apiVersion} $out/share/doc/glyph
          ${docgen}/bin/gi-docgen generate \
            --config ${docgenConfig "Highlighted code for Glyph"} \
            --add-include-path glyph \
            glyph-code/GlyphCode-${apiVersion}.gir
          mv GlyphCode-${apiVersion} $out/share/doc/glyph-code
          ${docgen}/bin/gi-docgen generate \
            --config ${docgenConfig "Markdown for Glyph"} \
            --add-include-path glyph \
            glyph-markdown/GlyphMarkdown-${apiVersion}.gir
          mv GlyphMarkdown-${apiVersion} $out/share/doc/glyph-markdown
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
            md4c
            tree-sitter
            gjs
            libglycin
            glycin-loaders
            (python3.withPackages (ps: [ps.pygobject3]))
          ]);

        GLYPH_TEST_GRAMMARS = pkgs.linkFarm "grammars" (with pkgs.tree-sitter-grammars; {
          python = tree-sitter-python;
          javascript = tree-sitter-javascript;
          python-source = tree-sitter-python.src;
        });
      };
    });
  };
}
