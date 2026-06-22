cmake_minimum_required(VERSION 3.10)
project(runner LANGUAGES CXX)

set(BINARY_NAME "mesh_sense")
set(APPLICATION_ID "com.omar.meshsense.appweather")

cmake_policy(SET CMP0063 NEW)

set(FLUTTER_MANAGED_CPP_TYPES_LIB
  "${CMAKE_CURRENT_SOURCE_DIR}/flutter/generated_plugin_registrant.h"
  "${CMAKE_CURRENT_SOURCE_DIR}/flutter/generated_plugin_registrant.cc"
)

add_executable(${BINARY_NAME}
  "main.cc"
  "my_application.cc"
  "my_application.h"
  ${FLUTTER_MANAGED_CPP_TYPES_LIB}
)

apply_standard_settings(${BINARY_NAME})

target_link_libraries(${BINARY_NAME} PRIVATE flutter)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GTK3)

foreach(plugin ${FLUTTER_LIBRARY_PLUGINS})
  target_link_libraries(${BINARY_NAME} PRIVATE ${plugin})
endforeach()

add_custom_command(
  OUTPUT "${FLUTTER_LIBRARY_DIR}/libflutter_linux_gtk.so" "${FLUTTER_LIBRARY_DIR}/icudtl.dat"
  COMMAND ${CMAKE_COMMAND} -E copy_if_different "${FLUTTER_LIBRARY_DIR}/libflutter_linux_gtk.so" "${FLUTTER_LIBRARY_DIR}/libflutter_linux_gtk.so"
  COMMAND ${CMAKE_COMMAND} -E copy_if_different "${FLUTTER_LIBRARY_DIR}/icudtl.dat" "${FLUTTER_LIBRARY_DIR}/icudtl.dat"
)

set(RESOURCES_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../build/flutter_assets")
add_custom_command(
  OUTPUT "${RESOURCES_DIR}"
  COMMAND ${CMAKE_COMMAND} -E copy_directory "${RESOURCES_DIR}" "${RESOURCES_DIR}"
)

# Install rules
install(TARGETS ${BINARY_NAME} DESTINATION "${CMAKE_INSTALL_PREFIX}")
install(FILES "${FLUTTER_LIBRARY_DIR}/libflutter_linux_gtk.so" DESTINATION "${CMAKE_INSTALL_PREFIX}/lib")
install(FILES "${FLUTTER_LIBRARY_DIR}/icudtl.dat" DESTINATION "${CMAKE_INSTALL_PREFIX}/data")
install(DIRECTORY "${RESOURCES_DIR}" DESTINATION "${CMAKE_INSTALL_PREFIX}/data")
