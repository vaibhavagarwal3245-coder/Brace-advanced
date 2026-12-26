#include <cstdio>
#include <typeinfo>
#include "p4_shapes.h"

int main() {
    Shape* s = makeCircle();
    Circle* c = dynamic_cast<Circle*>(s);
    printf("circle=%d square=%d typeid=%d\n",
           c ? c->radius : 0,
           dynamic_cast<Square*>(s) != nullptr,
           typeid(*s) == typeid(Circle));
    delete s;
}
