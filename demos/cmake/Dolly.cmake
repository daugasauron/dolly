set(CMAKE_DL_LIBS "")
# The libc holds pthread_create, but a program is threaded (threads@0 and the thread runtime) only
# when it links with -pthread: FindThreads takes the flag instead of settling for the libc.
set(CMAKE_HAVE_LIBC_PTHREAD FALSE)
set(THREADS_PREFER_PTHREAD_FLAG ON)
set(CMAKE_EXE_EXPORTS_C_FLAG "-rdynamic")
include(Platform/UnixPaths)

foreach(lang C CXX)
  set(CMAKE_${lang}_ARCHIVE_CREATE "<CMAKE_AR> rcs <TARGET> <OBJECTS>")
  set(CMAKE_${lang}_ARCHIVE_FINISH "")
  set(CMAKE_${lang}_USE_RESPONSE_FILE_FOR_OBJECTS 1)
endforeach()
