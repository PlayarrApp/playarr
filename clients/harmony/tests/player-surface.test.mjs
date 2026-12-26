import assert from "node:assert/strict";
import test from "node:test";
import { loadEts } from "./ets-loader.mjs";

globalThis.XComponentController = class {
  getXComponentSurfaceId() {
    return ""; // the callback id is then the surface id
  }
};
const { AvPlayerController } = await loadEts("player/AvPlayerController.ets");

function attached() {
  const controller = new AvPlayerController();
  const player = { surfaceId: "", released: false, off() {}, async release() { this.released = true; } };
  controller.player = player;
  return { controller, player, surface: controller.surfaceController };
}

test("a late destroy of the old surface leaves the new one and the player alone", () => {
  const { controller, player, surface } = attached();
  surface.onSurfaceCreated("mini");
  surface.onSurfaceCreated("full");
  surface.onSurfaceDestroyed("mini");
  assert.equal(player.surfaceId, "full");
  assert.equal(controller.surfaceId, "full");
  assert.equal(controller.isAttached(), true);
});

test("a restore survives the old surface going first, then the safety net is back", () => {
  const { controller, player, surface } = attached();
  surface.onSurfaceCreated("mini");
  controller.suppressSurfaceTeardownUntilNextSurface();
  surface.onSurfaceDestroyed("mini");
  assert.equal(controller.isAttached(), true);
  surface.onSurfaceCreated("full");
  assert.equal(player.surfaceId, "full");
  surface.onSurfaceDestroyed("full");
  assert.equal(controller.isAttached(), false);
});
