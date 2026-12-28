import { Euler, Object3D, Vector3 } from 'three';
import { describe, expect, it } from 'vitest';
import { blobShadow } from '../src/render/models/actors';
import { CowRig } from '../src/render/models/cowRig';
import { Herd } from '../src/systems/cows';

describe('a cow\'s shadow', () => {
  it('stays flat on the ground, turned her way, whatever she\'s doing', () => {
    let seed = 7;
    const random = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
    const herd = new Herd({ minX: -6, maxX: 6, minZ: -6, maxZ: 6 }, { x: 0, z: -5 }, random, () => {});
    const cow = herd.add();
    const model = new Object3D();
    model.add(blobShadow(1.4, 2.4, 1.6));
    const rig = new CowRig(model, 'fm_cow');
    const shadow = model.children[0]!;
    const acts = new Set<string>();
    let lowest = 0;
    for (let i = 0; i < 20 * 60 * 20; i++) {
      herd.update(0.05, true, null);
      const { pose } = cow;
      rig.apply(pose);
      model.updateMatrixWorld(true);
      const at = new Vector3().setFromMatrixPosition(shadow.matrixWorld);
      const up = new Vector3(0, 1, 0).transformDirection(shadow.matrixWorld);
      const ahead = new Vector3(0, 0, 1).transformDirection(shadow.matrixWorld);
      const way = new Vector3(0, 0, 1).applyEuler(new Euler(0, pose.heading, 0));
      const off = Math.max(at.distanceTo(new Vector3(pose.x, 0.05, pose.z)), up.distanceTo(new Vector3(0, 1, 0)), ahead.distanceTo(way));
      if (off > 1e-6) expect.fail(`${cow.act}: off by ${off}`);
      acts.add(cow.act);
      lowest = Math.min(lowest, pose.y);
    }
    // (It did cover her lying down, when her body's well below where it stands.)
    expect(acts).toContain('lying');
    expect(lowest).toBeLessThan(-0.3);
  });
});
