# Qt's platform on Dolly's page: display@0, input@0 and clipboard@0, whose clients a program
# links from Dolly's process sysroot, which cc searches.
# SPDX-License-Identifier: BSD-3-Clause

qt_internal_add_plugin(QDollyIntegrationPlugin
    OUTPUT_NAME qdolly
    PLUGIN_TYPE platforms
    DEFAULT_IF "dolly" IN_LIST QT_QPA_PLATFORMS
    SOURCES
        main.cpp
        qdolly.h
        qdollyinput.cpp
        qdollyintegration.cpp
        qdollyscreen.cpp
        qdollywindow.cpp
    LIBRARIES
        Qt::Core
        Qt::CorePrivate
        Qt::Gui
        Qt::GuiPrivate
        dolly-display
        dolly-input
        dolly-clipboard
)
