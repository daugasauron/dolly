# Ladybird's frontend on Dolly's whitney (demos/ladybird/ui, staged as UI/Dolly): one window, one view,
# a line of chrome. Its sources are their own stage's (ladybird-whitney): the libraries' stage
# (ladybird-libs) configures and builds everything else with empty files of these names, so that
# a frontend's edit costs its compile and the link (ladybird-stage.py).
set(DOLLY_UI_SOURCES main.cpp Application.cpp WebContentView.cpp BrowserWindow.cpp Keys.cpp Line.cpp)
foreach(source ${DOLLY_UI_SOURCES})
    if (NOT EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/${source})
        file(TOUCH ${CMAKE_CURRENT_SOURCE_DIR}/${source})
    endif()
endforeach()
add_executable(ladybird ${DOLLY_UI_SOURCES})
target_link_libraries(ladybird PRIVATE whitney mojo-rt mojo-gpu m)
create_ladybird_bundle(ladybird)
