const ONE = 10n ** 18n;

export function toInternal(amount: string, decimals = 6): bigint {
  const value = BigInt(amount);
  if (decimals === 18) return value;
  if (decimals < 18) return value * 10n ** BigInt(18 - decimals);
  return value / 10n ** BigInt(decimals - 18);
}

export function fromInternal(amount: bigint, decimals = 6): string {
  if (decimals === 18) return amount.toString();
  if (decimals < 18) return (amount / 10n ** BigInt(18 - decimals)).toString();
  return (amount * 10n ** BigInt(decimals - 18)).toString();
}

export function mulDown(a: bigint, b: bigint): bigint {
  return (a * b) / ONE;
}

export function notional(size: bigint, price: bigint): bigint {
  const abs = size < 0n ? -size : size;
  return mulDown(abs, price);
}

export function unrealizedPnl(size: bigint, entryPrice: bigint, markPrice: bigint): bigint {
  if (size === 0n || entryPrice === 0n) return 0n;
  return (size * (markPrice - entryPrice)) / ONE;
}

export function marginRequired(notionalValue: bigint, ratio: bigint): bigint {
  return mulDown(notionalValue, ratio);
}

export function liquidationPrice(
  size: bigint,
  entryPrice: bigint,
  collateral: bigint,
  maintenanceRatio: bigint
): bigint {
  if (size === 0n) return 0n;
  const abs = size < 0n ? -size : size;
  const mm = mulDown(mulDown(abs, entryPrice), maintenanceRatio);
  if (size > 0n) {
    const numerator = mulDown(abs, entryPrice) - collateral + mm;
    return numerator <= 0n ? 0n : (numerator * ONE) / abs;
  }
  const numerator = mulDown(abs, entryPrice) + collateral - mm;
  return (numerator * ONE) / abs;
}
