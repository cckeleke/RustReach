# Keep the pinned pub checkout untouched, including during parallel builds.
set(fx_target flutter_gpu_texture_renderer_plugin)
if(TARGET ${fx_target})
  get_target_property(fx_src ${fx_target} SOURCE_DIR)
  set(fx_dir "${CMAKE_CURRENT_LIST_DIR}")
  set(fx_out "${CMAKE_CURRENT_BINARY_DIR}/display_fx")
  find_program(fx_python NAMES python.exe python)
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${fx_dir}/adapt.py"
    "${fx_src}/d3d11_output.cpp" "${fx_src}/d3d11_output.h"
    "${fx_src}/flutter_gpu_texture_renderer_plugin.cpp" "${fx_src}/flutter_gpu_texture_renderer_plugin.h"
    "${fx_src}/flutter_gpu_texture_renderer_plugin_c_api.cpp")
  execute_process(COMMAND "${fx_python}" -X utf8 "${fx_dir}/adapt.py" "${fx_src}" "${fx_out}"
    RESULT_VARIABLE fx_result)
  if(NOT fx_result EQUAL 0)
    message(FATAL_ERROR "Could not adapt GPU renderer")
  endif()
  set_property(TARGET ${fx_target} PROPERTY SOURCES
    "${fx_out}/d3d11_output.cpp" "${fx_out}/flutter_gpu_texture_renderer_plugin.cpp"
    "${fx_out}/flutter_gpu_texture_renderer_plugin_c_api.cpp")
  target_include_directories(${fx_target} PRIVATE "${fx_dir}" "${fx_src}")
endif()
