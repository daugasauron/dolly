// gltf-undraco IN.glb OUT.glb: a glTF whose meshes are Draco-compressed
// (KHR_draco_mesh_compression), as plain glTF: its meshes decoded, its materials
// and textures kept, by Draco's own glTF reader and writer.
#include <cstdio>

#include "draco/io/file_reader_factory.h"
#include "draco/io/file_writer_factory.h"
#include "draco/io/gltf_decoder.h"
#include "draco/io/gltf_encoder.h"
#include "draco/io/stdio_file_reader.h"
#include "draco/io/stdio_file_writer.h"

int main(int argc, char **argv) {
  if (argc != 3) {
    std::fprintf(stderr, "usage: gltf-undraco IN.glb OUT.glb\n");
    return 2;
  }
  // Files through stdio: a static link drops the registrations Draco makes in its own library.
  draco::FileReaderFactory::RegisterReader(draco::StdioFileReader::Open);
  draco::FileWriterFactory::RegisterWriter(draco::StdioFileWriter::Open);
  draco::GltfDecoder decoder;
  auto scene = decoder.DecodeFromFileToScene(argv[1]);
  if (!scene.ok()) {
    std::fprintf(stderr, "gltf-undraco: %s: %s\n", argv[1], scene.status().error_msg());
    return 1;
  }
  draco::GltfEncoder encoder;
  const draco::Status written = encoder.EncodeFile(*scene.value(), argv[2]);
  if (!written.ok()) {
    std::fprintf(stderr, "gltf-undraco: %s: %s\n", argv[2], written.error_msg());
    return 1;
  }
  return 0;
}
