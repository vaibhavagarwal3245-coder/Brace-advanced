#include "tinyxml2.h"
#include <cstdio>
int main(){tinyxml2::XMLDocument d;d.Parse("<a>hi</a>");std::puts(d.FirstChildElement("a")->GetText());}
