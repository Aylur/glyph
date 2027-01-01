import Gio from "gi://Gio?version=2.0"
import GLib from "gi://GLib?version=2.0"
import Gly from "gi://Gly?version=2"
import Glyph from "gi://Glyph?version=0.1"
import { createState } from "gnim"

function sphere(size: number) {
  const pixels = new Uint8Array(size * size * 4)
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const dx = (2 * x) / size - 1
      const dy = (2 * y) / size - 1
      const distance = Math.hypot(dx, dy)
      const light = Math.max(0, 1 - Math.hypot(dx + 0.4, dy + 0.4) / 1.5)
      pixels.set(
        [60 + 195 * light, 90 * light, 255 * light, distance < 1 ? 255 : 0],
        (y * size + x) * 4,
      )
    }
  }
  return Glyph.Texture.new(new GLib.Bytes(pixels), size, size, 0)
}

function loadTexture(path: string): Promise<Glyph.Texture> {
  const loader = Gly.Loader.new(Gio.File.new_for_path(path))
  loader.set_accepted_memory_formats(Gly.MemoryFormatSelection.R8G8B8A8)

  return new Promise((resolve, reject) => {
    loader.load_async(null, (_, result) => {
      try {
        const image = loader.load_finish(result)
        image.next_frame_async(null, (_, result) => {
          try {
            const frame = image.next_frame_finish(result)
            resolve(
              Glyph.Texture.new(
                frame.get_buf_bytes(),
                frame.get_width(),
                frame.get_height(),
                frame.get_stride(),
              ),
            )
          } catch (error) {
            reject(error)
          }
        })
      } catch (error) {
        reject(error)
      }
    })
  })
}

function profileImagePath() {
  const paths = [
    `/var/lib/AccountsService/icons/${GLib.get_user_name()}`,
    `${GLib.get_home_dir()}/.face`,
  ]
  return paths.find((path) => GLib.file_test(path, GLib.FileTest.EXISTS))
}

export function ImageExample() {
  const [profile, setProfile] = createState<Glyph.Texture | null>(null)

  const path = profileImagePath()
  if (path) loadTexture(path).then(setProfile).catch(logError)

  return (
    <Glyph.Box spacing={1} orientation={Glyph.Orientation.VERTICAL}>
      <Glyph.Image
        halign={Glyph.Align.START}
        texture={sphere(240)}
        widthRequest={16}
      />
      <Glyph.Clamp
        halign={Glyph.Align.START}
        maximumSize={24}
        visible={profile.as((texture) => texture !== null)}
      >
        <Glyph.Image texture={profile} />
      </Glyph.Clamp>
    </Glyph.Box>
  )
}
