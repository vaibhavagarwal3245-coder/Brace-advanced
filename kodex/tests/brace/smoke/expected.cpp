#include <tl/expected.hpp>
#include <iostream>
int main(){tl::expected<int,int>e=5;std::cout<<*e<<"\n";}
