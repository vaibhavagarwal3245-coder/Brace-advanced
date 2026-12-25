#include <nlohmann/json.hpp>
#include <iostream>
int main(){auto j=nlohmann::json::parse(R"({"a":[1,2]})");std::cout<<j.dump()<<"\n";}
