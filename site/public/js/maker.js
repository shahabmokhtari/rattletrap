// Works out the sounds and cuts the discs away from the page, so that nothing on it ever stutters.
import { make, rng } from './sound.js';
import { bake } from './bake.js';
onmessage = ({ data: { id, seed, used } }) => {
  const r = rng(seed), names = new Set(), heard = new Set(used);
  for (let key = 0; key < 40; key++) { const sound = make(key, r, names, heard), field = bake(sound.cam.radius); postMessage({ id, key, sound, field }, [sound.data.buffer, field.buffer]); }
};
