# Car models

The three road-going race cars (the GT class) use these free 3D models. They are downloaded, not made here.

| file | model | author | licence | source |
|---|---|---|---|---|
| `coupe_a.glb` | "Sports Car" | Quaternius | CC0 1.0 (public domain) | https://poly.pizza/m/Gzj704DXdr |
| `coupe_c.glb` | "Sports Car" | Quaternius | CC0 1.0 (public domain) | https://poly.pizza/m/OyqKvX9xNh |
| `muscle_b.glb` | "Sports Car" | Quaternius | CC0 1.0 (public domain) | https://poly.pizza/m/1mkmFkAz5v |

CC0 needs no credit; it is given here anyway. The models are low-poly and are loaded by `scripts/imported_car_builder.gd`, which
splits the wheels off, resizes the car to its physics dimensions, repaints the body and adds the brake lights.

The open-wheel cars are built in code (`scripts/open_wheel_builder.gd`) and have no downloaded parts.

Other models that were looked at and **not** used: anything that is a copy of a real production car or carries a real maker's name
(the project never uses real car, team or sponsor names), and anything that needs a login or a licence that asks for credit in the game.
