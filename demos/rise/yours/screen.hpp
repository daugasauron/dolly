#pragma once
#include "ring.hpp"
#include <string>
struct size { int columns, rows; };
size terminal();
std::string picture(const std::vector<spot> &spots, size of);
