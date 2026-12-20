# Ladybird's frontend on Dolly's whitney (demos/ladybird/ui, staged as UI/Dolly): its windows, their
# tabs' views, Qt's chrome drawn with Dear ImGui (whitney's backend, demos/whitney/imgui). Its sources
# are their own stage's (ladybird-whitney): the libraries' stage (ladybird-libs) configures and builds
# everything else with an empty main.cpp, and ladybird-stage.py link compiles each source of this
# directory as main.cpp's command compiles it.
if (NOT EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/main.cpp)
    file(TOUCH ${CMAKE_CURRENT_SOURCE_DIR}/main.cpp)
endif()
add_executable(ladybird main.cpp)
target_include_directories(ladybird SYSTEM PRIVATE /usr/include/imgui)
target_link_libraries(ladybird PRIVATE whitney tina imgui mojo-rt mojo-gpu m)
create_ladybird_bundle(ladybird)
