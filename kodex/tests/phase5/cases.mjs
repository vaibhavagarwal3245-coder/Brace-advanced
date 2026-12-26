// Phase 5. Every case names the profile the app must choose. `out` is exact stdout.
const head = '#include <cstdio>\n#include <cstdlib>\n#include <exception>\n#include <stdexcept>\n#include <string>\n#include <vector>\n'
  + 'struct G{const char*n;~G(){printf("~%s ",n);}};\n';
const one = (name, decls, body, out, more = {}) => ({ name, profile: 'exceptions',
  files: { 'main.cpp': head + decls + '\nint main(){' + body + '}\n' }, out, ...more });

const cross = {
  'bank.h': '#pragma once\n#include <stdexcept>\n#include <cstdio>\nstruct Trace{const char*n;~Trace(){printf("~%s ",n);}};\n'
    + 'struct Insufficient:std::runtime_error{int missing;Insufficient(int m):std::runtime_error("insufficient"),missing(m){}};\n'
    + 'int withdraw(int balance,int amount);\n',
  'lib/check.cpp': '#include "../bank.h"\nint withdraw(int b,int a){Trace t{"callee"};if(a>b)throw Insufficient(a-b);return b-a;}\n',
  'main.cpp': '#include <cstdio>\n#include "bank.h"\nint main(){try{Trace t{"caller"};withdraw(5,9);}catch(const Insufficient&e){printf("%s %d",e.what(),e.missing);}}\n',
};

export const cases = [
  one('throw-int', '', 'try{throw 42;}catch(int v){printf("%d",v);}', '42'),
  one('builtin-types', '', 'try{throw 2.5;}catch(double d){printf("%.1f ",d);}try{throw "s";}catch(const char*s){printf("%s ",s);}'
    + 'try{throw \'c\';}catch(char c){printf("%c",c);}', '2.5 s c'),
  one('multiple-catch', '', 'for(int i=0;i<3;i++)try{if(i==0)throw 1;if(i==1)throw std::out_of_range("r");throw 1.0f;}'
    + 'catch(int){printf("int ");}catch(const std::logic_error&e){printf("logic=%s ",e.what());}catch(...){printf("all");}', 'int logic=r all'),
  one('standard-exceptions', '', 'try{throw std::runtime_error("a");}catch(const std::exception&e){printf("%s",e.what());}'
    + 'try{throw std::logic_error("b");}catch(const std::exception&e){printf("%s",e.what());}'
    + 'try{throw std::out_of_range("c");}catch(const std::logic_error&e){printf("%s",e.what());}', 'abc'),
  one('derived-by-base', 'struct B{virtual~B()=default;virtual int f()const{return 1;}};struct D:B{int f()const override{return 2;}};',
    'try{throw D();}catch(const B&b){printf("%d",b.f());}', '2'),
  one('nested-and-miss', '', 'try{G a{"o"};try{G b{"i"};throw 1;}catch(char){puts("no");}}catch(int){printf("outer");}', '~i ~o outer'),
  one('rethrow', '', 'try{try{throw std::runtime_error("x");}catch(...){printf("inner ");throw;}}catch(const std::runtime_error&e){printf("%s",e.what());}', 'inner x'),
  one('throw-from-handler', '', 'try{try{throw 1;}catch(int){throw 2.0;}}catch(double){printf("ok");}', 'ok'),
  one('across-functions', 'void c(){G g{"c"};throw 7;}void b(){G g{"b"};c();}void a(){G g{"a"};b();}',
    'try{a();}catch(int v){printf("%d",v);}', '~c ~b ~a 7'),
  one('constructor-throws', 'struct M{G g;M(const char*n):g{n}{}};struct C{M a{"a"},b{"b"};G c{"c"};C(){throw 1;}~C(){printf("WRONG");}};',
    'try{C x;}catch(int){printf("caught");}', '~c ~b ~a caught'),
  one('partial-array', 'int made=0;struct E{int id;E(){id=++made;if(id==3)throw 1;}~E(){printf("~%d ",id);}};',
    'try{E a[5];}catch(int){printf("ok");}', '~2 ~1 ok'),
  one('new-releases-memory', 'struct T{static void*operator new(size_t n){return std::malloc(n);}static void operator delete(void*p){printf("freed ");std::free(p);}T(){throw 1;}};',
    'try{new T;}catch(int){printf("ok");}', 'freed ok'),
  one('container-strong-guarantee', 'int copies=0;struct V{int v;V(int v):v(v){}V(const V&o):v(o.v){if(++copies==2)throw 1;}};',
    'std::vector<V>a;a.reserve(2);a.emplace_back(1);a.emplace_back(2);try{a.emplace_back(3);}catch(int){}printf("%zu %d %d",a.size(),a[0].v,a[1].v);', '2 1 2'),
  one('library-throws', '#include <map>\n#include <any>\n#include <optional>\n#include <variant>\n#include <functional>\n#include <new>',
    'std::vector<int>v;try{v.at(1);}catch(const std::out_of_range&){printf("vec ");}'
    + 'try{std::string("a").at(9);}catch(const std::out_of_range&){printf("str ");}'
    + 'try{std::stoi("zz");}catch(const std::invalid_argument&){printf("stoi ");}'
    + 'try{std::stoi("99999999999");}catch(const std::out_of_range&){printf("range ");}'
    + 'try{std::map<int,int>m;m.at(1);}catch(const std::out_of_range&){printf("map ");}'
    + 'try{std::optional<int>o;o.value();}catch(const std::exception&){printf("opt ");}'
    + 'try{std::any a=1;std::any_cast<char>(a);}catch(const std::bad_any_cast&){printf("any ");}'
    + 'try{std::variant<int,char>x=1;std::get<char>(x);}catch(const std::bad_variant_access&){printf("var ");}'
    + 'try{std::function<void()>f;f();}catch(const std::bad_function_call&){printf("fn ");}'
    + 'try{volatile size_t n=0x70000000;char*p=new char[n];printf("%p",p);}catch(const std::bad_alloc&){printf("alloc");}',
    'vec str stoi range map opt any var fn alloc'),
  one('rtti-now-throws', '#include <typeinfo>\nstruct B{virtual~B()=default;};struct D:B{};',
    'B b;try{(void)dynamic_cast<D&>(b);}catch(const std::bad_cast&){printf("cast ");}B*volatile p=nullptr;try{puts(typeid(*p).name());}catch(const std::bad_typeid&){printf("typeid");}', 'cast typeid'),
  one('exception-ptr', '', 'std::exception_ptr p;try{throw std::runtime_error("kept");}catch(...){p=std::current_exception();}'
    + 'try{std::rethrow_exception(p);}catch(const std::exception&e){printf("%s",e.what());}', 'kept'),
  one('nested-exception', '', 'try{try{throw 5;}catch(...){std::throw_with_nested(std::runtime_error("outer"));}}'
    + 'catch(const std::exception&e){printf("%s ",e.what());try{std::rethrow_if_nested(e);}catch(int v){printf("%d",v);}}', 'outer 5'),
  one('uncaught-exceptions-count', 'struct U{~U(){printf("%d",std::uncaught_exceptions());}};', 'try{U u;throw 1;}catch(int){}{U u;}', '10'),
  one('iostream', '#include <iostream>\n#include <sstream>\n#include <fstream>', 'std::ostringstream s;try{throw std::runtime_error("io");}catch(const std::exception&e){s<<e.what()<<3.5;}std::cout<<s.str()<<std::flush;'
    + 'std::ifstream f("nope");try{f.exceptions(std::ios::failbit);}catch(const std::ios_base::failure&){std::cout<<"+fail"<<std::flush;}', 'io3.5+fail'),
  one('static-init-and-recursion', 'int depth(int n){G*volatile none=nullptr;(void)none;if(n==0)throw 1;try{return depth(n-1);}catch(int){throw;}}',
    'try{depth(200);}catch(int){printf("deep");}', 'deep'),
  one('set-terminate', 'void h(){printf("mine");fflush(stdout);std::_Exit(3);}', 'std::set_terminate(h);throw 1;', 'mine', { code: 3 }),
  one('noexcept-violation-stops', 'void f()noexcept{throw 1;}', 'puts("before");try{f();}catch(int){puts("WRONG");}', 'before\n',
    { trap: true, err: /terminating/ }),
  one('uncaught-is-reported', '', 'printf("before ");throw std::runtime_error("nobody catches");', 'before ',
    { trap: true, err: /terminating.*std::runtime_error.*nobody catches/ }),
  one('uncaught-unwinds-then-reports', 'int main_(){G g{"g"};throw 1;}', 'return main_();', '~g ', { trap: true, err: /terminating.*int/ }),
  { name: 'main-with-args', profile: 'exceptions', out: '1', files: { 'main.cpp': '#include <cstdio>\nint main(int argc,char**){try{throw argc;}catch(int v){printf("%d",v);}}' } },
  { name: 'cross-file', profile: 'exceptions', files: cross, out: '~callee ~caller insufficient 4' },
  { name: 'cross-file-cached', profile: 'exceptions', files: cross, out: '~callee ~caller insufficient 4', reused: true },
  { name: 'mixed-c-and-cpp', profile: 'exceptions', out: 'c=5 caught', files: {
    'five.c': 'int five(void){int try = 5; return try;}',
    'main.cpp': '#include <cstdio>\nextern "C" int five(void);\nint main(){try{printf("c=%d ",five());throw 1;}catch(int){printf("caught");}}' } },
  { name: 'c-program-unchanged', profile: undefined, out: '3', files: { 'main.c': '#include <stdio.h>\nint main(void){int throw = 3;printf("%d", throw);return 0;}' }, entry: 'main.c' },
  { name: 'words-in-comments-and-strings', profile: 'standard', out: 'try catch throw', files: { 'main.cpp': '#include <cstdio>\n// throw try catch\nint main(){/* catch */printf("try catch throw");}' } },
  { name: 'plain-program-is-standard', profile: 'standard', out: '3', files: { 'main.cpp': '#include <cstdio>\n#include <vector>\nint main(){std::vector<int>v{1,2,3};printf("%zu",v.size());}' } },
  { name: 'header-selects-exceptions', profile: 'exceptions', out: 'h', files: { 'main.cpp': '#include "x.h"\nint main(){f();}',
    'x.h': '#include <cstdio>\ninline void f(){try{throw 1;}catch(int){printf("h");}}' } },
  { name: 'other-program-does-not-select', profile: 'standard', out: 'a', files: { 'main.cpp': '#include <cstdio>\nint main(){printf("a");}',
    'other/main.cpp': 'int main(){try{}catch(...){}}' } },
  { name: 'feature-macro', profile: 'exceptions', out: 'on', files: { 'main.cpp': '#include <cstdio>\nint main(){\n#ifdef __cpp_exceptions\nprintf("on");\n#else\nprintf("off");\n#endif\n}' } },
  { name: 'macro-hidden-throw-retries', profile: 'exceptions', out: 'r', files: { 'main.cpp': '#include <cstdio>\n#include "m.h"\nint main(){RUN;}',
    'm.h': '#define CAT(a,b) a##b\n#define RUN CAT(t,ry){CAT(thr,ow) 1;}CAT(cat,ch)(int){printf("r");}' } },
  { name: 'unrelated-error-no-retry', profile: 'standard', buildError: /undeclared identifier/, files: { 'main.cpp': 'int main(){nothing();}' } },
  { name: 'real-compile-error-is-shown', profile: 'exceptions', buildError: /undeclared identifier/, files: { 'main.cpp': 'int main(){try{nothing();}catch(...){}}' } },
];
