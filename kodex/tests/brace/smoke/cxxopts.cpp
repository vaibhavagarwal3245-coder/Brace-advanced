#include <cxxopts.hpp>
#include <iostream>
int main(int c,char**v){cxxopts::Options o("a");o.add_options()("n","",cxxopts::value<int>()->default_value("7"));auto r=o.parse(c,v);std::cout<<r["n"].as<int>()<<"\n";}
