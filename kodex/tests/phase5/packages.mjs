// Catalog packages in the exception profile: their errors must be catchable.
// Run after tests/brace/run.sh, which downloads the package files into build/brace-test/store.
// Usage: node packages.mjs <host-binary>
import fs from 'node:fs';
import { buildApp, runWasm, tc } from '../phase3/app.mjs';

const { packages } = JSON.parse(fs.readFileSync(tc + '/packages/catalog.json', 'utf8'));
const store = new URL('../../build/brace-test/store/', import.meta.url).pathname;
function plan(name) {
  const p = packages.find((x) => x.name === name), v = p.versions[0], prefix = `deps/${name}/`;
  const files = {};
  for (const f of v.files) files[prefix + f.path] = fs.readFileSync(`${store}${name}/${v.version}/${f.path}`, 'utf8');
  const sources = p.sources.map((s) => prefix + s);
  for (const item of p.bundle) {
    const relative = item.split('/').slice(1).join('/');
    files[prefix + relative] = fs.readFileSync(`${tc}/packages/${item}`, 'utf8');
    if (item.endsWith('.cc')) sources.push(prefix + relative);
  }
  return { files, sources, args: [...p.include.map((i) => `-Iwork/${prefix}${i}`), ...p.args, ...p.libs] };
}

const cases = {
  'nlohmann-json': ['#include <nlohmann/json.hpp>\n#include <cstdio>\nint main(){try{(void)nlohmann::json::parse("{bad");}catch(const nlohmann::json::parse_error&){printf("caught");}}', 'caught'],
  fmt: ['#include <fmt/format.h>\n#include <cstdio>\nint main(){try{(void)fmt::format(fmt::runtime("{:d}"),"x");}catch(const fmt::format_error&){printf("caught");}}', 'caught'],
  cxxopts: ['#include <cxxopts.hpp>\n#include <cstdio>\nint main(){cxxopts::Options o("a");const char*v[]={"a","--nope"};try{o.parse(2,v);}catch(const std::exception&){printf("caught");}}', 'caught'],
  'tl-expected': ['#include <tl/expected.hpp>\n#include <cstdio>\nint main(){tl::expected<int,int>e=tl::make_unexpected(1);try{e.value();}catch(const std::exception&){printf("caught");}}', 'caught'],
  doctest: ['#define DOCTEST_CONFIG_IMPLEMENT_WITH_MAIN\n#include <doctest/doctest.h>\n#include <stdexcept>\nTEST_CASE("t"){REQUIRE(1==1);try{throw std::runtime_error("x");}catch(const std::exception&){}}', 'SUCCESS'],
  catch2: ['#include <catch_amalgamated.hpp>\n#include <stdexcept>\nTEST_CASE("t"){REQUIRE_THROWS_AS(throw std::runtime_error("x"),std::runtime_error);}', 'All tests passed'],
  googletest: ['#include <gtest/gtest.h>\n#include <stdexcept>\nTEST(a,b){EXPECT_THROW(throw std::runtime_error("x"),std::runtime_error);}', 'PASSED'],
};

let failed = 0;
for (const [name, [main, want]] of Object.entries(cases)) {
  if (process.env.ONLY && process.env.ONLY !== name) continue;
  let note = '';
  try {
    const r = await buildApp({ files: { 'main.cpp': main }, entry: 'main.cpp', cppPlan: plan(name) });
    const run = r.ok ? runWasm(process.argv[2], r.wasm) : null;
    if (!(r.profile === 'exceptions' && run?.code === 0 && run.out.includes(want))) {
      note = `profile ${r.profile}; ` + (run ? `exit ${run.code} ${run.out.slice(-300)} ${run.err.slice(-300)}`
        : r.diagnostics.split('\n').filter((l) => /error|undefined/.test(l)).slice(0, 4).join('\n'));
    }
  } catch (error) { note = error.message; }
  if (note) failed++;
  console.log(`${note ? 'FAIL' : 'PASS'}  ${name}${note ? '\n      ' + note : ''}`);
}
process.exit(failed ? 1 : 0);
