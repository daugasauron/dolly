#pragma once
#include "maths.hpp"
#include <vector>
struct spot { point at; double light; };
std::vector<spot> ring(double time, int across); // close enough together for so many pixels across
