# Car models

The open-wheel cars AR-26, AR-23, AR-10 and AR-04 are built in code (`scripts/open_wheel_builder.gd`) and have no downloaded parts.
The GT cars and their free Quaternius models were removed.

## Personal-use model (not for redistribution)

| file | model | source | licence |
|---|---|---|---|
| `racecar_rc13.glb` (+ `racecar_rc13_*.png` textures) | "RC-13" open-wheel race car, with its own cockpit, driver, wheels and tyres | free listing "f 1 race car" on https://www.cgtrader.com/free-3d-models/car/racing-car/f-1-race-car (file `racecar-rc-13.zip`) | the listing's royalty-free licence, taken for the owner's personal, non-commercial play; its livery carries real sponsor decals, so **do not publish or distribute the game with this file** |

It is the body of the RC-13 car (`CarDatabase._rc13`), which drives with the AR-04's physics. `ImportedCarBuilder` splits the wheels off
(`spec.model_rear_wheels` names the rear pair), scales the car to `spec.body_length` and keeps the model's own materials.
