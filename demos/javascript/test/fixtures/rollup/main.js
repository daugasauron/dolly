// The browser test's input for Rollup: modules to join, an export to drop, and one a plugin supplies.
import { area, perimeter } from "./shapes.js";
import unit from "virtual:unit";

export const describe = (width, height) => `${area(width, height)} ${unit}², ${perimeter(width, height)} ${unit} around`;
export default class Room {
  #sides;
  constructor(...sides) { this.#sides = sides; }
  get label() { return describe(...this.#sides); }
}
