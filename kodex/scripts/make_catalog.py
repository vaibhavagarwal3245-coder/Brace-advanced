#!/usr/bin/env python3
"""Regenerates Toolchain/packages/catalog.json. usage: make_catalog.py <dir with the extracted release tarballs>"""
import hashlib, json, pathlib, re, sys
LIBS = pathlib.Path(sys.argv[1])
CODE = re.compile(r"(\.(h|hh|hpp|cc|cpp|inl|ipp|tpp)|/[A-Za-z0-9_]+)$")
P = []

def version(repo, tag, local, ver, paths):
    files = []
    for want in paths:
        base = LIBS / local / want
        for f in sorted([base] if base.is_file() else base.rglob("*")):
            rel = f.relative_to(LIBS / local).as_posix()
            if f.is_file() and CODE.search("/" + rel):
                files.append({"path": rel, "url": f"https://raw.githubusercontent.com/{repo}/{tag}/{rel}",
                              "sha256": hashlib.sha256(f.read_bytes()).hexdigest()})
    return {"version": ver, "files": files}

def package(name, title, licence, versions, include, sources=(), args=(), libs=(), bundle=(), languages=("cpp",), note=""):
    P.append(dict(name=name, title=title, license=licence, target="wasm32-wasip1", languages=list(languages),
                  include=list(include), sources=list(sources), args=list(args), libs=list(libs), bundle=list(bundle),
                  note=note, versions=versions))

package("fmt", "{fmt} formatting", "MIT",
        [version("fmtlib/fmt", "11.2.0", "fmt", "11.2.0", ["include", "src/format.cc"]),
         version("fmtlib/fmt", "10.2.1", "fmt10", "10.2.1", ["include", "src/format.cc", "src/os.cc"])],
        ["include"], ["src/format.cc"], ["-DFMT_EXCEPTIONS=0", "-DFMT_USE_EXCEPTIONS=0", "-DFMT_CONSTEVAL=", "-include", "cstdlib"])
package("nlohmann-json", "nlohmann/json", "MIT",
        [version("nlohmann/json", "v3.12.0", "json", "3.12.0", ["single_include"]),
         version("nlohmann/json", "v3.11.3", "json311", "3.11.3", ["single_include"])],
        ["single_include"], args=["-DJSON_NOEXCEPTION"], note="Parse errors abort instead of throwing.")
package("eigen", "Eigen linear algebra (core modules)", "MPL-2.0",
        [version("eigen-mirror/eigen", "3.4.0", "eigen", "3.4.0", ["Eigen"])], ["."], args=["-DEIGEN_NO_EXCEPTIONS"])
package("catch2", "Catch2 tests", "BSL-1.0",
        [version("catchorg/Catch2", "v3.8.1", "catch2", "3.8.1", ["extras/catch_amalgamated.hpp", "extras/catch_amalgamated.cpp"])],
        ["extras"], ["extras/catch_amalgamated.cpp"], ["-DCATCH_CONFIG_DISABLE_EXCEPTIONS", "-DCATCH_CONFIG_NO_POSIX_SIGNALS"],
        note="A failed REQUIRE ends the run. First compile is slow.")
package("googletest", "GoogleTest", "BSD-3-Clause",
        [version("google/googletest", "v1.16.0", "gtest", "1.16.0", ["googletest/include", "googletest/src"])],
        ["googletest/include", "googletest"],
        ["googletest/src/gtest%s.cc" % n for n in ["", "-assertion-result", "-filepath", "-matchers", "-port", "-printers", "-test-part", "-typed-test", "_main"]],
        ["-DGTEST_HAS_EXCEPTIONS=0", "-DGTEST_HAS_PTHREAD=0", "-DGTEST_HAS_STREAM_REDIRECTION=0",
         "-D_WASI_EMULATED_MMAN"], ["-lwasi-emulated-mman"], ["gtest/brace_gtest.cc"], note="No death tests. Do not define your own main().")
package("doctest", "doctest", "MIT", [version("doctest/doctest", "v2.4.12", "doctest", "2.4.12", ["doctest/doctest.h"])],
        ["."], args=["-DDOCTEST_CONFIG_NO_EXCEPTIONS_BUT_WITH_ALL_ASSERTS", "-DDOCTEST_CONFIG_NO_POSIX_SIGNALS"])
package("cxxopts", "cxxopts option parser", "MIT", [version("jarro2783/cxxopts", "v3.3.1", "cxxopts", "3.3.1", ["include"])],
        ["include"], args=["-DCXXOPTS_NO_EXCEPTIONS", "-DCXXOPTS_NO_RTTI"], note="Brace runs programs without arguments.")
package("magic_enum", "magic_enum", "MIT", [version("Neargye/magic_enum", "v0.9.7", "magic_enum", "0.9.7", ["include"])], ["include"])
package("glm", "GLM graphics maths", "MIT", [version("g-truc/glm", "1.0.1", "glm", "1.0.1", ["glm"])], ["."])
package("tinyxml2", "TinyXML-2", "Zlib", [version("leethomason/tinyxml2", "11.0.0", "tinyxml2", "11.0.0", ["tinyxml2.h", "tinyxml2.cpp"])],
        ["."], ["tinyxml2.cpp"])
package("tl-expected", "tl::expected", "CC0-1.0", [version("TartanLlama/expected", "v1.1.0", "expected", "1.1.0", ["include"])],
        ["include"], args=["-DTL_EXPECTED_EXCEPTIONS_ENABLED=0"])
package("sdl2", "SDL2 + SDL2_ttf (Brace compatibility subset)", "Brace; stb_truetype public domain; DejaVu font licence",
        [{"version": "brace-1", "files": []}], ["include"], ["src/brace_sdl.c", "src/brace_ttf.c"],
        bundle=["sdl2/include/SDL2/SDL.h", "sdl2/include/SDL2/SDL_ttf.h", "sdl2/src/brace_sdl.c", "sdl2/src/brace_ttf.c", "sdl2/src/stb_truetype.h"],
        languages=["c", "cpp"], note="Not upstream SDL2. No audio, images, threads or timers.")
out = pathlib.Path(__file__).resolve().parent.parent / "ATHARVCode/Toolchain/packages/catalog.json"
out.write_text(json.dumps({"runtime": "wasm32-wasip1", "packages": P}, indent=1))
print({p["name"]: [len(v["files"]) for v in p["versions"]] for p in P})
