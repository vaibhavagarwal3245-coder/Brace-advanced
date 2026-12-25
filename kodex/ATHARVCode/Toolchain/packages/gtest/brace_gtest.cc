// GoogleTest flags normally defined in gtest-death-test.cc, which cannot build for WASI.
#include <string>
namespace testing {
std::string FLAGS_gtest_death_test_style = "fast";
bool FLAGS_gtest_death_test_use_fork = false;
std::string FLAGS_gtest_internal_run_death_test;
}
