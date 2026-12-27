import { Wallet, TypedDataDomain, keccak256, toUtf8Bytes } from "ethers";
import { Order } from "./types";

export const ORDER_TYPES = {
  Order: [
    { name: "trader", type: "address" },
    { name: "marketId", type: "bytes32" },
    { name: "side", type: "uint8" },
    { name: "orderType", type: "uint8" },
    { name: "price", type: "uint256" },
    { name: "size", type: "uint256" },
    { name: "expiry", type: "uint256" },
    { name: "nonce", type: "uint256" },
    { name: "flags", type: "uint8" }
  ]
};

export function marketIdFromSymbol(symbol: string): string {
  return keccak256(toUtf8Bytes(symbol));
}

export function domain(chainId: number, verifyingContract: string): TypedDataDomain {
  return {
    name: "PerpDEX",
    version: "1",
    chainId,
    verifyingContract
  };
}

export async function signOrder(
  wallet: Wallet,
  order: Order,
  chainId: number,
  clearingHouse: string
): Promise<string> {
  return wallet.signTypedData(domain(chainId, clearingHouse), ORDER_TYPES, order);
}

export function nextNonce(): number {
  return Date.now();
}
