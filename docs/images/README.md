# Gantry artwork

`gantry.svg` is the README mark. The fork echoes the app icon drawn by
`scripts/make-icon.swift`. The two drawings are independent. The browser
windows in `social-preview.svg` illustrate routing. The picker and Rules
screenshots come from `scripts/screenshots.sh`.

Keep the tile gradient and the drawing inside the translated group in
`social-preview.svg` in sync with `gantry.svg`. Both SVGs stand alone.
The preview uses Helvetica Neue on macOS. Font substitution can change
text widths, so check the exported PNG before uploading it.

To export with Chrome on macOS, run this from the repository root with
`chrome` set to the path to the Chrome executable.

```bash
for name in gantry social-preview; do
  size=256,256
  if [[ $name = social-preview ]]; then size=1280,640; fi
  "$chrome" --headless --no-first-run --disable-background-networking \
    --user-data-dir="$PWD/build/artwork-chrome" --hide-scrollbars \
    --force-device-scale-factor=1 --default-background-color=00000000 \
    --window-size="$size" --screenshot="$PWD/docs/images/$name.png" \
    "file://$PWD/docs/images/$name.svg" || break
done
```

Use `social-preview.png` for the repository's social preview on GitHub.
