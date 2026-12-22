// entry/src/test/TitleBalance.test.ts: core/TitleBalance.ts against titles Chrome's `text-wrap: balance` broke (Android TV notes).
import { test } from "node:test";
import { strict as assert } from "node:assert";

import { balanceTitle } from "../main/ets/core/TitleBalance";

// Widths measured in Chrome (Nunito Sans 560, 69.12 px, 9ch box of 373 px) for the words these titles are made of.
const SPANS: Record<string, number> = {
  "2": 36.5, "2 Cold": 161.71875, "2 Cold 2": 211.34375, "2 Cold 2 Stormy": 420.046875, "Cold": 112.09375,
  "Cold 2": 161.71875, "Cold 2 Stormy": 370.421875, "2 Stormy": 245.203125, "Stormy": 195.578125,
  "The": 103.875, "The 5th": 208.234375, "The 5th Tide": 382.890625, "5th": 91.234375, "5th Tide": 265.890625,
  "Tide": 161.53125, "6": 36.5, "6 Underpass": 412.578125, "Underpass": 362.96875,
};
const measure = (text: string): number => SPANS[text] ?? 9999;

test("a last single word is avoided, as Chrome", () => {
  assert.equal(balanceTitle("2 Cold 2 Stormy", measure, 373), "2 Cold\n2 Stormy");
});

test("two lines split where the widths are most even", () => {
  assert.equal(balanceTitle("The 5th Tide", measure, 373), "The 5th\nTide");
});

test("a title that fits stays whole", () => {
  assert.equal(balanceTitle("Tide", measure, 373), "Tide");
});

test("a word wider than the box gets a line of its own", () => {
  assert.equal(balanceTitle("6 Underpass", measure, 373), "6\nUnderpass");
});
