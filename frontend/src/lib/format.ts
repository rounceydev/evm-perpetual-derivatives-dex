export function formatUnits(value: string | number | bigint, decimals = 18, digits = 2): string {
  const raw = typeof value === "bigint" ? value : BigInt(value || 0);
  const base = 10n ** BigInt(decimals);
  const whole = raw / base;
  const frac = raw % base;
  const fracStr = frac.toString().padStart(decimals, "0").slice(0, digits);
  return `${whole.toLocaleString()}.${fracStr}`;
}

export function formatPrice(value: string): string {
  return formatUnits(value, 18, 2);
}
