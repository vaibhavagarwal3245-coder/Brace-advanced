#pragma once
struct Shape { virtual ~Shape() = default; };
struct Circle : Shape { int radius = 2; };
struct Square : Shape { int side = 3; };
Shape* makeCircle();
