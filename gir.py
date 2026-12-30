import argparse
import html
import os
import re
import subprocess
import xml.etree.ElementTree as ET

NAMESPACES = {
    "": "http://www.gtk.org/introspection/core/1.0",
    "c": "http://www.gtk.org/introspection/c/1.0",
    "glib": "http://www.gtk.org/introspection/glib/1.0",
}

LISTS = ("GLib.List", "GLib.SList")


# valac fails on gi-docgen compliant markdown and gi-docgen removes valadoc's
# ulink, so comments use the valadoc notation which is turned into markdown here
def ulink_to_markdown(text: str):
    return re.sub(r'<ulink url="(.*?)">(.*?)</ulink>', r"[\2](\1)", text)


# valadoc makes a paragraph of every list item, which would space out the list
def paragraphs_to_markdown(text: str):
    text = re.sub(r"\s*</para>\s*<para>", "\n\n", text)
    text = text.replace("<para>", "").replace("</para>", "")
    return re.sub(r"^(- .*)\n\n(?=- )", r"\1\n", text, flags=re.MULTILINE)


# valadoc wraps long lines even in the middle of a link
def join_links(text: str):
    return re.sub(
        r"\[[\w\n]+@[\w\n:.-]+\]",
        lambda link: link.group().replace("\n", ""),
        text,
    )


# Fix "Can't convert untyped array to JS value"
# https://gitlab.gnome.org/GNOME/vala/-/issues/1212
def fix_properties(root: ET.Element):
    for owner in root.iter():
        if owner.tag.rsplit("}", 1)[-1] not in ("class", "interface"):
            continue

        methods = {m.get("name"): m for m in owner.findall("method", NAMESPACES)}
        for prop in owner.findall("property", NAMESPACES):
            name = "get_" + prop.get("name", "").replace("-", "_")
            getter = methods.get(name)
            if getter is None:
                continue

            returned = getter.find("return-value", NAMESPACES)
            type = prop.find("type", NAMESPACES)
            is_list = type is not None and type.get("name") in LISTS
            is_array = is_list or prop.find("array", NAMESPACES) is not None
            is_nullable = returned is not None and returned.get("nullable") == "1"
            if is_array or is_nullable:
                prop.set("getter", name)


def fix_gir(gir: str, out: str, header: str):
    for prefix, uri in NAMESPACES.items():
        ET.register_namespace(prefix, uri)

    tree = ET.parse(gir)
    root = tree.getroot()

    for doc in root.findall(".//doc", NAMESPACES):
        if doc.text:
            text = paragraphs_to_markdown(html.unescape(doc.text))
            doc.text = join_links(ulink_to_markdown(text))

    if (include := root.find("c:include", NAMESPACES)) is not None:
        include.set("name", header)

    fix_properties(root)
    tree.write(out, encoding="utf-8", xml_declaration=True)


parser = argparse.ArgumentParser()
parser.add_argument("--package", default="glyph")
parser.add_argument("--pkg", action="append", default=[])
parser.add_argument("--vapidir", action="append", default=[])
parser.add_argument("out")
parser.add_argument("sources", nargs="+")
args = parser.parse_args()
gir = os.path.basename(args.out)

subprocess.run(
    [
        "valadoc",
        "--force",
        "-o",
        f"docs-{args.package}",
        "--package-name",
        args.package,
        "--gir",
        gir,
        "--pkg=glib-2.0",
        "--pkg=gobject-2.0",
        "--pkg=gio-2.0",
        "--pkg=posix",
        *(f"--pkg={pkg}" for pkg in args.pkg),
        *(f"--vapidir={path}" for path in args.vapidir),
        *args.sources,
    ],
    check=True,
)
fix_gir(gir, args.out, f"{args.package}.h")
