export const area = (width, height) => width * height;
export function perimeter(width, height) { return 2 * (width + height); }
export function* unused() { yield* [area, perimeter]; }
