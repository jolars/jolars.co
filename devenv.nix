{
  pkgs,
  inputs,
  ...
}:

let
  # Keep the Worker runtime current without changing computational dependencies.
  workersPkgs = import inputs.workers-nixpkgs {
    system = pkgs.stdenv.hostPlatform.system;
  };
  new-post = pkgs.writeShellScriptBin "new-post" ''
    ${builtins.readFile ./scripts/new-post.sh}
  '';
  # LaTeX for rendering the CV to PDF. A medium scheme plus the font and
  # icon packages the CV partials pull in (academicons, fontawesome6,
  # libertine), which live in fontsextra and aren't in the base schemes.
  tex = pkgs.texlive.combine {
    inherit (pkgs.texlive)
      scheme-medium
      academicons
      fontawesome6
      libertine
      enumitem
      microtype
      fancyhdr
      etoolbox
      ;
  };
  # Quarto requires a newer Pandoc than the pinned nixpkgs provides.
  pandoc = inputs.nix-pandoc-bin.packages.${pkgs.stdenv.hostPlatform.system}.default;

  # eulerr 8.1.0 ships the Rust-backed Eunoia core; the nixpkgs pin is still on
  # the old C++ 7.1.0. Build it straight from the CRAN source, which vendors its
  # crates (src/rust/vendor.tar.xz) for an offline compile, so we only need a
  # Rust toolchain on top of base R. This is the current release, so it lives in
  # src/contrib; once a newer eulerr ships, CRAN moves it to
  # src/contrib/Archive/eulerr/ and the URL below must gain that Archive/eulerr/
  # segment (as happened to 8.0.0).
  eulerr = pkgs.rPackages.buildRPackage {
    pname = "eulerr";
    version = "8.1.0";
    src = pkgs.fetchurl {
      url = "https://cran.r-project.org/src/contrib/Archive/eulerr/eulerr_8.1.0.tar.gz";
      sha256 = "sha256-45+2h8dnwwOY3fRq8tszvivThVo8FCGUEKu0dRXrxHE=";
    };
    nativeBuildInputs = [
      pkgs.cargo
      pkgs.rustc
    ];
    # configure uses `#!/usr/bin/env sh`, which the build sandbox lacks.
    postPatch = "patchShebangs configure";
  };

  # Python bindings for Eunoia, not in nixpkgs. Install the prebuilt PyPI wheel
  # and patch its compiled extension to find libgcc.
  eunoia = pkgs.python3.pkgs.buildPythonPackage {
    pname = "eunoia";
    version = "0.4.0";
    format = "wheel";
    src = pkgs.fetchurl {
      url = "https://files.pythonhosted.org/packages/32/c1/8c6b9653839ec29a7653035c98d28976a7b95547dacf35aea6c8eb9f8d94/eunoia-0.4.0-cp311-abi3-manylinux_2_28_x86_64.whl";
      hash = "sha256-dKOe6QwhJK4vV1ZEiUmzHKCMVNSmXmYJBt+l9GgfKkk=";
    };
    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    buildInputs = [ pkgs.stdenv.cc.cc.lib ];
    propagatedBuildInputs = with pkgs.python3.pkgs; [
      matplotlib
      narwhals
      numpy
    ];
    pythonImportsCheck = [ "eunoia" ];
  };

  datamongerR = pkgs.rPackages.buildRPackage {
    pname = "datamonger";
    version = "0.3.1";
    src = pkgs.fetchurl {
      urls = [
        "https://cran.r-project.org/src/contrib/datamonger_0.3.1.tar.gz"
        "https://cran.r-project.org/src/contrib/Archive/datamonger/datamonger_0.3.1.tar.gz"
      ];
      hash = "sha256-eQEEitKKVdKE0TpSq7DC7eUscSOXSyJQqFS5w5T0Orc=";
    };
    nativeBuildInputs = [
      pkgs.cargo
      pkgs.rustc
      pkgs.xz
    ];
    propagatedBuildInputs = with pkgs.rPackages; [
      curl
      digest
      filelock
      jsonlite
      Matrix
    ];
    postPatch = "patchShebangs configure";
  };

  portalocker = pkgs.python3.pkgs.buildPythonPackage {
    pname = "portalocker";
    version = "4.4.2";
    format = "wheel";
    src = pkgs.fetchurl {
      url = "https://files.pythonhosted.org/packages/e8/43/bca094221a0f9f592fe1e982d090a92075aa302ecaa92c94cc6268a39b2c/portalocker-4.4.2-py3-none-any.whl";
      sha256 = "e661b91af34fc1806740f8e0e42990fe55cd85cbae55675ac48a400a9656a51b";
    };
  };

  datamongerPython = pkgs.python3.pkgs.buildPythonPackage {
    pname = "datamonger";
    version = "0.9.0";
    format = "wheel";
    src = pkgs.fetchurl {
      url = "https://files.pythonhosted.org/packages/1a/3d/450869b2e033731c18b53f3ef0e82ac20a75e051d2afd5d54dcdcf1e7b58/datamonger-0.9.0-cp311-abi3-manylinux2014_x86_64.manylinux_2_17_x86_64.whl";
      hash = "sha256-b4hy6uiUuzBmPmaOdWPU+GIcE05WXjy0vVRIFEHnNG0=";
    };
    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    buildInputs = [ pkgs.stdenv.cc.cc.lib ];
    propagatedBuildInputs = with pkgs.python3.pkgs; [
      numpy
      pandas
      platformdirs
      portalocker
      scipy
    ];
    pythonImportsCheck = [ "datamonger" ];
  };

  gisetteSelector = builtins.fromJSON (
    builtins.readFile ./blog/2026-12-15-datamonger/.datamonger/selector.json
  );
  gisetteFiles = {
    "train.libsvm.gz" = "efa1e30eb422958d38696f6e7ac8683f17d2153402a78a4a43a512191a9c2816";
    "validation.libsvm.gz" = "5b68b03f81f1ecb5d13822337d66a603633dde7d32b53c40ef110fd7d7fbb357";
    "test-features.csv.gz" = "7b1de06c6b8af4cd1fe02c305e115db65381b8c0fb4219d2e97637095a4dbe4a";
  };
  gisetteObjects = [
    {
      name = "store-v1/indexes/sha256/${gisetteSelector.index_sha256}";
      path = pkgs.fetchurl {
        url = gisetteSelector.index_url;
        sha256 = gisetteSelector.index_sha256;
      };
    }
  ]
  ++ pkgs.lib.mapAttrsToList (file: sha256: {
    name = "store-v1/artifacts/sha256/${sha256}";
    path = pkgs.fetchurl {
      name = file;
      url = "https://zenodo.org/api/records/23508592/files/${file}/content";
      inherit sha256;
    };
  }) gisetteFiles;
  # Datamonger's portable store requires regular files.
  gisetteStore = pkgs.runCommand "datamonger-gisette-store" { } (
    pkgs.lib.concatMapStringsSep "\n" (
      { name, path }: ''install -Dm444 "${path}" "$out/${name}"''
    ) gisetteObjects
  );

  sortedl1 = (
    pkgs.python3.pkgs.buildPythonPackage rec {
      pname = "sortedl1";
      version = "1.1.0";
      pyproject = true;

      src = pkgs.fetchPypi {
        inherit pname version;
        hash = "sha256-bon1d6r18eayuqhhK8zAckFWGSilX3eUc213HSeO2dQ=";
      };

      dontUseCmakeConfigure = true;

      build-system = [
        pkgs.python3.pkgs.scikit-build-core
        pkgs.python3.pkgs.pybind11
        pkgs.cmake
        pkgs.ninja
      ];

      dependencies = with pkgs.python3.pkgs; [
        numpy
        scikit-learn
        scipy
        furo
        sphinx-copybutton
        myst-parser
        pytest
      ];

      disabledTests = [
        "test_cdist"
      ];

      pythonImportsCheck = [
        "sortedl1"
      ];
    }
  );

  # The Python environment that ends up on PATH and that reticulate points at
  # (see RETICULATE_PYTHON below), so knitr `{python}` chunks can import eunoia.
  pythonEnv = pkgs.python3.withPackages (ps: [
    ps.matplotlib
    ps.numpy
    ps.pandas
    ps.jupyter
    ps.openai
    ps.pillow
    ps.requests
    sortedl1
    eunoia
    datamongerPython
  ]);
in
{
  packages = with pkgs; [
    imagemagick
    new-post
    tex
    quartoMinimal
    chromium
    pandoc
    bashInteractive
    cmake
    go-task
    google-lighthouse
    lychee
    rustfmt
    julia-bin
    nodejs
    workersPkgs.wrangler
  ];

  tasks."news:new" = {
    description = "Scaffold a news post with today's date";
    input.title = "News title";
    package = pkgs.python3;
    exec = ''
      import json
      import os
      import re
      from datetime import date
      from pathlib import Path

      title = json.loads(os.environ["DEVENV_TASK_INPUT"])["title"]
      if not isinstance(title, str):
          raise SystemExit("The news title must be a string.")
      title = title.strip()
      slug = re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")
      if not slug:
          raise SystemExit("The news title must contain a letter or number (a-z, 0-9).")

      today = date.today().isoformat()
      path = Path("news") / f"{today}-{slug}.qmd"
      try:
          with path.open("x", encoding="utf-8") as post:
              post.write(
                  f"---\ntitle: {json.dumps(title)}\ndate: {today}\n"
                  "description: >\n  Add your announcement here.\n---\n"
              )
      except FileExistsError:
          raise SystemExit(f"Refusing to overwrite {path}.")
      print(f"Created news post at: {path}")
    '';
  };

  # Pin quarto to pandoc-bin deterministically, regardless of PATH
  # order (quarto's own pandoc lookup doesn't strictly follow PATH).
  env.QUARTO_PANDOC = "${pandoc}/bin/pandoc";
  # reticulate (used by the knitr engine for `{python}` chunks) honors this over
  # any auto-discovery, so the eulerr/eunoia blog post renders against the env
  # that actually has eunoia installed.
  env.RETICULATE_PYTHON = "${pythonEnv}/bin/python";
  env.DATAMONGER_POST_STORE = "${gisetteStore}";

  languages = {
    r = {
      enable = true;
      package = (
        pkgs.rWrapper.override {
          packages =
            (with pkgs.rPackages; [
              SLOPE
              ggplot2
              jsonlite
              maps
              qualpalr
              rgl
              reticulate
              venneuler
              languageserver
              JuliaCall
              magick
            ])
            ++ [
              eulerr
              datamongerR
            ];
        }
      );
    };

    julia = {
      enable = true;
      package = pythonEnv;
    };

    python = {
      enable = true;
    };
  };

  # git-hooks.hooks = {
  #   panache-format.enable = true;
  # };
}
