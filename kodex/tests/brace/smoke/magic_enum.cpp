#include <magic_enum/magic_enum.hpp>
#include <iostream>
enum class C{RED};int main(){std::cout<<magic_enum::enum_name(C::RED)<<"\n";}
