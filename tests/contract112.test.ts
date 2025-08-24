import { describe, expect, it } from "vitest";
import { Cl } from "@stacks/transactions";

describe("Game Asset Bridge contract tests", () => {
  it("allows registering a game", () => {
    const walletAddress = "ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5";
    
    const registerCall = simnet.callPublicFn(
      "contract1", 
      "register-game", 
      [
        Cl.stringAscii("game1"),
        Cl.stringUtf8("Fantasy RPG")
      ], 
      walletAddress
    );
    
    expect(registerCall.result).toBeOk(Cl.bool(true));
  });

  it("allows minting an asset", () => {
    const gameOwner = "ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5";
    const player = "ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG";
    
    // First register a game
    simnet.callPublicFn(
      "contract1", 
      "register-game", 
      [
        Cl.stringAscii("game1"),
        Cl.stringUtf8("Fantasy RPG")
      ], 
      gameOwner
    );
    
    // Then mint an asset
    const mintCall = simnet.callPublicFn(
      "contract1",
      "mint-asset",
      [
        Cl.stringAscii("game1"),
        Cl.stringUtf8("Legendary Sword"),
        Cl.stringUtf8("A powerful sword forged by ancient dragons"),
        Cl.stringUtf8("https://example.com/sword.png"),
        Cl.stringAscii("legendary"),
        Cl.stringUtf8('{"attack": 100, "durability": 500}'),
        Cl.principal(player)
      ],
      gameOwner
    );
    
    // The mint function returns the token ID
    expect(mintCall.result).toBeOk(Cl.uint(1));
  });

  it("allows getting an asset", () => {
    const gameOwner = "ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5";
    const player = "ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG";
    
    // Register game
    simnet.callPublicFn(
      "contract1", 
      "register-game", 
      [
        Cl.stringAscii("game1"),
        Cl.stringUtf8("Fantasy RPG")
      ], 
      gameOwner
    );
    
    // Mint an asset
    simnet.callPublicFn(
      "contract1",
      "mint-asset",
      [
        Cl.stringAscii("game1"),
        Cl.stringUtf8("Legendary Sword"),
        Cl.stringUtf8("A powerful sword forged by ancient dragons"),
        Cl.stringUtf8("https://example.com/sword.png"),
        Cl.stringAscii("legendary"),
        Cl.stringUtf8('{"attack": 100, "durability": 500}'),
        Cl.principal(player)
      ],
      gameOwner
    );
    
    // Get the asset
    const getAssetCall = simnet.callReadOnlyFn(
      "contract1",
      "get-asset",
      [Cl.uint(1)],
      gameOwner
    );
    
    // Check that we get a some value (asset exists)
    expect(getAssetCall.result.type).toBe('some');
  });
});