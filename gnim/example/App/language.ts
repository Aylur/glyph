import Gio from "gi://Gio?version=2.0"
import GlyphCode from "gi://GlyphCode?version=0.1"

function fetch(url: string, revision: string, cancellable: Gio.Cancellable) {
  return new Promise<GlyphCode.Language>((resolve, reject) => {
    GlyphCode.Language.fetch(
      url,
      revision,
      null,
      null,
      cancellable,
      (_, result) => {
        try {
          resolve(GlyphCode.Language.fetch_finish(result))
        } catch (error) {
          reject(error)
        }
      },
    )
  })
}

function getUrl(lang: string): [url: string, revision: string] | null {
  switch (lang) {
    case "js":
    case "javascript":
      return [
        "https://github.com/tree-sitter/tree-sitter-javascript",
        "58404d8cf191d69f2674a8fd507bd5776f46cb11",
      ]
    default:
      return null
  }
}

export async function fetchLanguage(
  lang: string,
  cancellable: Gio.Cancellable,
) {
  const url = getUrl(lang)
  if (url) return fetch(...url, cancellable)
  return null
}
