# Review 1: mule (art director)

Seen in the game at 2.5 and 10 m (`engine/slice/out/art/review/mule_near.png`, `mule_mid.png`) and in your previews. It reads as a mule and the pack is good (saddle frame, red blanket, panniers, bedroll): keep all of that. Your note on the brief is right: ears at 1.75 m stay below the 1.80 m capsule; keep 1.75. Fix these, nothing else:

1. **Legs are sticks.** They read thinner than real and stiff, like a table's. Make them 30 to 40 % thicker overall, with readable joints: a knee (front, at about 0.45 m) and a hock (hind, at about 0.55 m, angled back) as clear bulges; the forearm and gaskin (upper legs) much thicker than the cannon bones, flowing into the body with no pinch. STYLE.md: chunky.
2. **Hooves are black boxes.** Make each a short tapered cylinder (8 sides), wider at the ground (12 cm) than at the top (9 cm), 8 to 9 cm tall, dark `leather` (0.20, 0.16, 0.12) as briefed, not black; a pale band of hair (the coronet) above each is welcome.
3. **Mane:** a thin dark strip. Make it a short upright brush 6 to 8 cm tall along the neck's top, in 5 to 7 chunky tufts, ending between the ears in a small forelock.
4. **Coat:** reads warm brown in the sun; shift the base toward grey-brown (0.40, 0.35, 0.30) and keep the pale muzzle and belly. The muzzle's pale patch reads almost white: (0.66, 0.60, 0.52).
5. **Ears:** keep them long, but give each a visible inner face (a darker hollow, (0.25, 0.20, 0.17)) so the pair reads from the front, and splay them 10 to 15 degrees apart.
- Keep the triangle count under 12 000, `CHECK OK mule`. The mule's records now live in `content/defs/art_meshes.rec` / `art_collision.rec` and `engine/trials/asset_check/assets.rec` (asset_mule #a085): `records.rec` here is only a pointer. If the bounds change by more than 2 cm, write the new `size` and boxes in your report (do not edit those files): the art director updates them.
