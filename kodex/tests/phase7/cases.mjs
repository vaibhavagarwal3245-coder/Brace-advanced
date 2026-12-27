// out: exact stdout of a successful run.
const main = (includes, body) => ({ 'main.cpp': `${includes.map((i) => `#include <${i}>`).join('\n')}\n#include <iostream>\nint main(){\n${body}\n}\n` });
export const cases = [
  { name: 'thread-join', out: '42\n', files: main(['thread'], 'int x=0; std::thread t([&]{x=42;}); t.join(); std::cout<<x<<"\\n";') },
  { name: 'mutex-recursive-once', out: '8000 1\n', files: main(['thread', 'mutex', 'vector'],
    'std::mutex m; std::recursive_mutex r; std::once_flag f; int n=0, once=0; std::vector<std::thread> v; for(int i=0;i<8;i++) v.emplace_back([&]{ std::call_once(f,[&]{once++;}); for(int k=0;k<1000;k++){ std::lock_guard<std::recursive_mutex> a(r); std::lock_guard<std::recursive_mutex> b(r); std::unique_lock<std::mutex> c(m); n++; }}); for(auto&t:v)t.join(); std::cout<<n<<" "<<once<<"\\n";') },
  { name: 'atomic', out: '40000\n', files: main(['thread', 'atomic', 'vector'],
    'std::atomic<int> n{0}; std::vector<std::thread> v; for(int i=0;i<4;i++) v.emplace_back([&]{for(int k=0;k<10000;k++)n++;}); for(auto&t:v)t.join(); std::cout<<n<<"\\n";') },
  // Each thread waits for the other one, so this only finishes if both really run at once.
  { name: 'real-overlap', out: 'both\n', files: main(['thread', 'atomic'],
    'std::atomic<int> a{0}; auto f=[&]{a++; while(a<2){}}; std::thread x(f),y(f); x.join(); y.join(); std::cout<<"both\\n";') },
  { name: 'condition-variable', out: '7\n', files: main(['thread', 'mutex', 'condition_variable'],
    'std::mutex m; std::condition_variable cv; int v=0; std::thread t([&]{std::unique_lock<std::mutex> l(m); cv.wait(l,[&]{return v!=0;}); std::cout<<v<<"\\n";}); {std::lock_guard<std::mutex> l(m); v=7;} cv.notify_one(); t.join();') },
  { name: 'promise-future', out: '5\n', files: main(['thread', 'future'],
    'std::promise<int> p; auto f=p.get_future(); std::thread t([&]{p.set_value(5);}); std::cout<<f.get()<<"\\n"; t.join();') },
  { name: 'packaged-task', out: '9\n', files: main(['thread', 'future'],
    'std::packaged_task<int(int)> k([](int x){return x*x;}); auto f=k.get_future(); std::thread t(std::move(k),3); std::cout<<f.get()<<"\\n"; t.join();') },
  { name: 'async', out: '3 deferred-same-thread\n', files: main(['future', 'thread'],
    'auto a=std::async(std::launch::async,[]{return 1;}); auto b=std::async([]{return 2;}); auto id=std::this_thread::get_id(); auto d=std::async(std::launch::deferred,[&]{return std::this_thread::get_id()==id;}); std::cout<<a.get()+b.get()<<(d.get()?" deferred-same-thread":" other")<<"\\n";') },
  { name: 'many-async', out: '328350\n', files: main(['future', 'vector'],
    'long s=0; for(int round=0;round<10;round++){ std::vector<std::future<int>> v; for(int i=round*10;i<round*10+10;i++) v.push_back(std::async(std::launch::async,[i]{return i*i;})); for(auto&f:v)s+=f.get(); } std::cout<<s<<"\\n";') },
  { name: 'c-pthread', out: '11\n', entry: 'main.c', files: { 'main.c': '#include <pthread.h>\n#include <stdio.h>\nstatic void*f(void*p){*(int*)p=11;return 0;}\nint main(void){int x=0;pthread_t t;if(pthread_create(&t,0,f,&x))return 1;pthread_join(t,0);printf("%d\\n",x);return 0;}\n' } },
  { name: 'stl-regression', out: '1 2 3 6 hi 4 5 2\n', files: main(['thread', 'vector', 'algorithm', 'numeric', 'memory', 'optional', 'variant', 'string_view', 'map', 'chrono', 'filesystem', 'random', 'any', 'functional', 'tuple'],
    'std::vector<int> v{3,1,2}; std::stable_sort(v.begin(),v.end()); for(int x:v)std::cout<<x<<" "; auto s=std::make_shared<int>(4); std::weak_ptr<int> w=s; std::optional<std::string_view> o="hi"; std::variant<int,char> var=5; std::map<int,int> m{{1,1},{2,2}}; std::any an=1; std::mt19937 g(1); (void)g(); auto t0=std::chrono::steady_clock::now(); std::this_thread::sleep_for(std::chrono::milliseconds(20)); if(std::chrono::steady_clock::now()-t0<std::chrono::milliseconds(20))return 2; std::cout<<std::accumulate(v.begin(),v.end(),0)<<" "<<*o<<" "<<*w.lock()<<" "<<std::get<int>(var)<<" "<<m.size()<<"\\n";') },
  { name: 'sdl-with-thread', out: 'sdl 0\n', packages: ['sdl2'], files: { 'main.cpp': '#include <SDL2/SDL.h>\n#include <thread>\n#include <cstdio>\nint main(){ int r=-1; std::thread t([&]{r=0;}); t.join(); if(SDL_Init(SDL_INIT_VIDEO))return 1; printf("sdl %d\\n",r); SDL_Quit(); return 0; }\n' } },
  // Expected failures.
  { name: 'uncaught-in-thread-traps', trap: true, files: main(['thread', 'cstdlib'], 'std::thread t([]{std::abort();}); t.join();') },
  { name: 'unjoined-thread-terminates', trap: true, files: main(['thread'], 'std::thread t([]{});') },
  { name: 'exceptions-plus-threads', buildError: /cannot be used in the same program/, files: main(['thread'], 'try{}catch(...){}') },
];
