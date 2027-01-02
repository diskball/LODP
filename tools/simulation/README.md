# Campaign simulation

A model of 8 v 8 pilots over two-hour Sundays, used to compare campaign rules. It is not DCS. Rules were copied from the v11 mission scripts. How pilots fly and how often they are lost is assumed (`ASSUME` in `lodp_sim.py`), so compare rules with it, don't predict scores.

- `lodp_sim.py`: the model and the comparison of rules. `python3 lodp_sim.py 100 loose` runs 100 campaigns per variant. Results are in `results-loose.json` and `results-organised.json`.
- `map3_two_sundays.py`, `map3_deadline.py`: fewer bases on map 3, and the deadline after two Sundays.
- `five_battle_maps.py`: three maps of 5 bases against one map of 8 coast bases.

The results behind v15: a deadline on map 3 decides it in two Sundays, fewer bases alone do not, and the 8-base map is as even as the one with 15.
