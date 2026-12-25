#include <Eigen/Dense>
#include <iostream>
int main(){Eigen::Matrix2d a;a<<2,0,0,4;Eigen::Vector2d b(2,8);Eigen::Vector2d x=a.colPivHouseholderQr().solve(b);std::cout<<x(0)<<" "<<x(1)<<"\n";}
