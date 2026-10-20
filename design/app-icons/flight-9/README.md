# flight-9

Back to the minimal look of `06-envelope-flight`. The flat ink envelope sits level and centred, with
06's cream V flap. A flat wax seal with an uneven edge sits where the flap closes. 06's wing shape,
now with an orange gradient (deep orange at the base to light orange at the tips), comes out from
behind each lower corner. The original cream background is unchanged.

- `09a-corner-wings`: the base layout, with an orange seal.
- `09b-raised`: wings turned steeper, rising more upright.
- `09c-open`: wings turned flatter, spread wide.
- `09d-gold-seal`: as 09a, with a gold seal.
- `09e-wine-seal`: as 09a, with a wine-red seal.

`contact-sheet.png`: 06 first, then 09a–09e, on light and on dark.
Source: `src/build.py`. `python3 src/build.py [a b c d e]` rebuilds.

## The app icon

`09i-right-2` is the shipped icon: 09b's raised wings with a wine seal, the left wing turned
slightly flatter, the right wing a touch smaller, and both moved 14 px in toward the envelope.

`python3 src/build.py appicon r2` writes `09i-right-2-appicon.png`, a full-bleed opaque 1024 px
layer (cream gradient to the edges; the system draws the rounded shape and shadow). Copy it to
`app/Hermes/AppIcon.icon/Assets/hermes.png`.
