#include <fmt/format.h>
#include <fmt/ranges.h>
#include <vector>
int main(){fmt::print("{} {:.2f} {}\n",42,3.14159,std::vector<int>{1,2});}
