# Third-party assets

## Quaternius (CC0 1.0, public domain)

Low-poly models by **Quaternius** — https://quaternius.com — released under
[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). No attribution is required,
but credit is given here with thanks.

Used from these packs (FBX versions), in `assets/quaternius/`:

| Folder    | Pack                          | Used for |
|-----------|-------------------------------|----------|
| `nature/` | Ultimate Nature Pack          | spruces, pines, birches, oaks, willows, apple trees, bushes, rocks; snowy spruces in Finland and on the vidda |
| `farm/`   | Farm Buildings                | silos, hen houses and wells on the Vestdalen and Skåne farms |
| `cars/`   | Cars / Ultimate Vehicles      | the parked and traffic cars (sedans, SUVs, sports cars, taxis, police) |
| `public/`, `trains/`, `ships/`, `town/` | Public Transport, Trains, Ships, Buildings | copied for later use, not placed yet |

The models are baked at load time (`scripts/model_lib.gd`): each model's parts and flat-colour
materials are merged into one vertex-coloured mesh so a whole forest of one kind is one draw call.
If the folder is missing the game falls back to its own procedural shapes.


## Fonts in the sign atlas

assets/signs/signs.png is painted with DejaVu Sans/Serif (Bitstream Vera licence), Liberation Sans (SIL OFL), Poppins and Lora (SIL OFL). All shop names are made up.
