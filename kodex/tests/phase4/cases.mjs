// Phase 4 (RTTI on, exceptions off). `out` is exact stdout. `trap`/`buildError` mark intended failures.
const head = '#include <cstdio>\n#include <typeinfo>\n#include <typeindex>\n';
const one = (name, code, out, more = {}) => ({ name, files: { 'main.cpp': head + code }, out, ...more });
const BD = 'struct B{virtual ~B()=default;};struct D:B{};struct E:B{};';

const shapes = {
  'shapes.h': '#pragma once\nstruct Shape{virtual ~Shape()=default;};\nstruct Circle:Shape{int r=2;};\nstruct Square:Shape{};\n'
    + 'template<class T>struct Box:Shape{};\nShape* makeCircle();\nShape* makeBox();\nconst void* circleName();\n',
  'src/shapes.cpp': '#include <typeinfo>\n#include "../shapes.h"\nShape* makeCircle(){return new Circle;}\nShape* makeBox(){return new Box<int>;}\n'
    + 'const void* circleName(){return &typeid(Circle);}\n',
  'main.cpp': '#include <cstdio>\n#include <typeinfo>\n#include "shapes.h"\nint main(){Shape* c=makeCircle();Shape* b=makeBox();\n'
    + 'auto* p=dynamic_cast<Circle*>(c);printf("%d %d %d %d %d\\n",p?p->r:0,dynamic_cast<Square*>(c)==nullptr,typeid(*c)==typeid(Circle),\n'
    + 'dynamic_cast<Box<int>*>(b)!=nullptr,*static_cast<const std::type_info*>(circleName())==typeid(*c));delete c;delete b;}\n',
};

export const cases = [
  one('cast-success-and-failure', BD + 'int main(){B* p=new D;printf("%d %d",dynamic_cast<D*>(p)!=nullptr,dynamic_cast<E*>(p)==nullptr);delete p;}', '1 1'),
  one('cast-null-pointer', BD + 'int main(){B* p=nullptr;printf("%d",dynamic_cast<D*>(p)==nullptr);}', '1'),
  one('reference-cast-success', BD + 'int main(){D d;B& b=d;D& r=dynamic_cast<D&>(b);printf("%d",&r==&d);}', '1'),
  one('typeid-ordinary', 'int main(){int i=0;printf("%d %d",typeid(i)==typeid(int),typeid(i)!=typeid(long));}', '1 1'),
  one('typeid-polymorphic', BD + 'int main(){D d;B& r=d;printf("%d %d",typeid(r)==typeid(D),typeid(r)!=typeid(B));}', '1 1'),
  one('typeid-non-polymorphic-is-static', 'struct B{};struct D:B{};int main(){D d;B& r=d;printf("%d",typeid(r)==typeid(B));}', '1'),
  one('type-info-name-hash', 'struct Zed{};int main(){const std::type_info& t=typeid(Zed);printf("%s %d",t.name(),t.hash_code()==typeid(Zed).hash_code());}', '3Zed 1'),
  one('type-index-map', '#include <map>\n' + BD + 'int main(){std::map<std::type_index,int>m{{typeid(D),4},{typeid(E),5}};E e;B& r=e;printf("%d",m[typeid(r)]);}', '5'),
  one('multiple-inheritance-cross-cast', 'struct L{virtual ~L()=default;int a=1;};struct R{virtual ~R()=default;int b=2;};struct M:L,R{};\n'
    + 'int main(){M m;L* l=&m;R* r=dynamic_cast<R*>(l);printf("%d %d",r?r->b:0,dynamic_cast<M*>(r)==&m);}', '2 1'),
  one('virtual-diamond', 'struct A{virtual ~A()=default;};struct L:virtual A{};struct R:virtual A{};struct M:L,R{};\n'
    + 'int main(){M m;A* a=&m;printf("%d %d",dynamic_cast<M*>(a)==&m,dynamic_cast<R*>(a)!=nullptr);}', '1 1'),
  one('ambiguous-base-is-null', 'struct A{virtual ~A()=default;};struct L:A{};struct R:A{};struct X{virtual ~X()=default;};struct M:L,R,X{};\n'
    + 'int main(){M m;X* x=&m;printf("%d",dynamic_cast<A*>(x)==nullptr);}', '1'),
  one('private-base-is-null', 'struct A{virtual ~A()=default;};struct X{virtual ~X()=default;};struct M:private A,public X{};\n'
    + 'int main(){M m;X* x=&m;printf("%d",dynamic_cast<A*>(x)==nullptr);}', '1'),
  one('cast-to-most-derived-void', 'struct L{virtual ~L()=default;};struct R{virtual ~R()=default;};struct M:L,R{};\n'
    + 'int main(){M m;R* r=&m;printf("%d",dynamic_cast<void*>(r)==static_cast<void*>(&m));}', '1'),
  one('standard-stream-classes', '#include <sstream>\n#include <iostream>\nint main(){std::stringstream s;std::iostream* i=&s;\n'
    + 'printf("%d %d",dynamic_cast<std::stringstream*>(i)!=nullptr,typeid(*i)==typeid(std::stringstream));}', '1 1'),
  { name: 'cross-file', files: shapes, out: '2 1 1 1 1\n' },
  { name: 'cross-file-cached-rebuild', files: shapes, out: '2 1 1 1 1\n', reused: true },
  { name: 'mixed-c-and-cpp', files: { 'main.cpp': head + 'extern "C" int five(void);' + BD + 'int main(){D d;B* p=&d;printf("%d%d",five(),dynamic_cast<D*>(p)!=nullptr);}',
    'five.c': 'int five(void){return 5;}' }, out: '51' },
  // Without exception syntax the standard profile is used, so these two still stop.
  one('failed-reference-cast-stops', BD + 'int main(){B b;puts("before");fflush(stdout);(void)dynamic_cast<D&>(b);puts("after");}', 'before\n', { trap: true }),
  one('typeid-of-null-stops', BD + 'int main(){B* volatile p=nullptr;puts("before");fflush(stdout);puts(typeid(*p).name());}', 'before\n', { trap: true }),
  one('try-compiles-since-phase5', 'int main(){try{throw 1;}catch(...){puts("ok");}}', 'ok\n'),
];
