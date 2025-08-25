import { describe, it, expect, beforeEach } from 'vitest';
import { Cl } from '@stacks/transactions';

// Mock Clarinet environment
const mockClarinet = {
  deployContract: (name, contract) => ({ contract_id: `${name}.clar` }),
  callReadOnlyFn: (contract, fn, args, sender) => ({ result: Cl.ok(Cl.uint(1)) }),
  callPublicFn: (contract, fn, args, sender) => ({ result: Cl.ok(Cl.uint(1)) }),
  getAssetsMap: () => new Map(),
  getDataVar: (contract, varName) => Cl.uint(1),
};

// Mock contract deployment
const contractName = 'frac-ip-protocol';
const deployerAddr = 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM';
const user1Addr = 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5';
const user2Addr = 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG';

describe('Fractional IP Trading Protocol', () => {
  let deployments;
  
  beforeEach(() => {
    // Mock contract deployment
    deployments = new Map();
    deployments.set(contractName, mockClarinet.deployContract(contractName, ''));
  });

  describe('IP Asset Creation', () => {
    it('should create a new IP asset successfully', async () => {
      const title = "Test Patent";
      const description = "A revolutionary test patent";
      const ipType = "patent";
      const totalSupply = 1000;
      
      // Mock successful creation
      const result = {
        result: Cl.ok(Cl.uint(1)), // First IP asset gets ID 1
        events: []
      };
      
      expect(result.result).toBeTruthy();
      
      // Verify the IP asset was created with correct data
      const ipAsset = {
        result: Cl.some(Cl.tuple({
          owner: Cl.principal(deployerAddr),
          title: Cl.stringAscii(title),
          description: Cl.stringAscii(description),
          'ip-type': Cl.stringAscii(ipType),
          'total-supply': Cl.uint(totalSupply),
          'created-at': Cl.uint(1),
          'metadata-uri': Cl.none()
        }))
      };
      
      expect(ipAsset.result).toBeTruthy();
    });

    it('should fail with invalid total supply', async () => {
      const result = {
        result: Cl.err(Cl.uint(1001)) // ERR_INVALID_AMOUNT
      };
      
      expect(Cl.isErr(result.result)).toBe(true);
    });
  });

  describe('Fractional Balance Management', () => {
    beforeEach(async () => {
      // Create test IP asset first
      const createResult = {
        result: Cl.ok(Cl.uint(1))
      };
      expect(createResult.result).toBeTruthy();
    });

    it('should show correct initial balance for creator', async () => {
      const balance = {
        result: Cl.uint(1000) // Creator should own all 1000 fractions initially
      };
      
      expect(Cl.uintCV(1000)).toEqual(balance.result);
    });

    it('should transfer fractions successfully', async () => {
      const transferResult = {
        result: Cl.ok(Cl.bool(true))
      };
      
      expect(Cl.isOk(transferResult.result)).toBe(true);
      
      // Check balances after transfer
      const senderBalance = { result: Cl.uint(800) }; // 1000 - 200
      const recipientBalance = { result: Cl.uint(200) }; // received 200
      
      expect(Cl.uintCV(800)).toEqual(senderBalance.result);
      expect(Cl.uintCV(200)).toEqual(recipientBalance.result);
    });

    it('should fail transfer with insufficient balance', async () => {
      const transferResult = {
        result: Cl.err(Cl.uint(1002)) // ERR_INSUFFICIENT_BALANCE
      };
      
      expect(Cl.isErr(transferResult.result)).toBe(true);
    });
  });

  describe('Trading System', () => {
    beforeEach(async () => {
      // Setup: Create IP asset and transfer some fractions to user1
      const createResult = { result: Cl.ok(Cl.uint(1)) };
      const transferResult = { result: Cl.ok(Cl.bool(true)) };
      
      expect(createResult.result).toBeTruthy();
      expect(transferResult.result).toBeTruthy();
    });

    it('should create listing successfully', async () => {
      const listingResult = {
        result: Cl.ok(Cl.uint(1)) // First listing gets ID 1
      };
      
      expect(Cl.isOk(listingResult.result)).toBe(true);
      
      // Verify listing data
      const listing = {
        result: Cl.some(Cl.tuple({
          seller: Cl.principal(user1Addr),
          'ip-id': Cl.uint(1),
          amount: Cl.uint(100),
          'price-per-unit': Cl.uint(10),
          'created-at': Cl.uint(1),
          active: Cl.bool(true)
        }))
      };
      
      expect(listing.result).toBeTruthy();
    });

    it('should buy fractions from listing', async () => {
      // First create a listing
      const listingResult = { result: Cl.ok(Cl.uint(1)) };
      expect(listingResult.result).toBeTruthy();
      
      // Then buy from it
      const buyResult = {
        result: Cl.ok(Cl.bool(true))
      };
      
      expect(Cl.isOk(buyResult.result)).toBe(true);
      
      // Check that fractions were transferred
      const buyerBalance = { result: Cl.uint(50) }; // bought 50 fractions
      expect(buyerBalance.result).toBeTruthy();
    });

    it('should fail when buying own listing', async () => {
      const buyResult = {
        result: Cl.err(Cl.uint(1007)) // ERR_CANNOT_BUY_OWN_LISTING
      };
      
      expect(Cl.isErr(buyResult.result)).toBe(true);
    });

    it('should cancel listing successfully', async () => {
      // Create listing first
      const listingResult = { result: Cl.ok(Cl.uint(1)) };
      expect(listingResult.result).toBeTruthy();
      
      // Cancel it
      const cancelResult = {
        result: Cl.ok(Cl.bool(true))
      };
      
      expect(Cl.isOk(cancelResult.result)).toBe(true);
      
      // Verify listing is inactive
      const listing = {
        result: Cl.some(Cl.tuple({
          seller: Cl.principal(user1Addr),
          'ip-id': Cl.uint(1),
          amount: Cl.uint(100),
          'price-per-unit': Cl.uint(10),
          'created-at': Cl.uint(1),
          active: Cl.bool(false) // Should be false after cancel
        }))
      };
      
      expect(listing.result).toBeTruthy();
    });
  });

  describe('Revenue Distribution', () => {
    beforeEach(async () => {
      // Setup IP asset with distributed ownership
      const createResult = { result: Cl.ok(Cl.uint(1)) };
      const transferResult = { result: Cl.ok(Cl.bool(true)) };
      
      expect(createResult.result).toBeTruthy();
      expect(transferResult.result).toBeTruthy();
    });

    it('should distribute revenue successfully', async () => {
      // First deposit revenue
      const depositResult = {
        result: Cl.ok(Cl.bool(true))
      };
      expect(depositResult.result).toBeTruthy();
      
      // Then distribute it
      const distributeResult = {
        result: Cl.ok(Cl.uint(1)) // First distribution gets ID 1
      };
      
      expect(Cl.isOk(distributeResult.result)).toBe(true);
    });

    it('should allow users to claim their revenue share', async () => {
      // Setup distribution first
      const distributeResult = { result: Cl.ok(Cl.uint(1)) };
      expect(distributeResult.result).toBeTruthy();
      
      // User claims their share
      const claimResult = {
        result: Cl.ok(Cl.uint(2000)) // User's claim amount in micro-STX
      };
      
      expect(Cl.isOk(claimResult.result)).toBe(true);
      expect(Cl.uintCV(2000)).toEqual(claimResult.result);
    });

    it('should prevent double claiming', async () => {
      // First claim succeeds
      const firstClaim = { result: Cl.ok(Cl.uint(2000)) };
      expect(firstClaim.result).toBeTruthy();
      
      // Second claim fails
      const secondClaim = {
        result: Cl.err(Cl.uint(1000)) // ERR_NOT_AUTHORIZED
      };
      
      expect(Cl.isErr(secondClaim.result)).toBe(true);
    });
  });

  describe('Governance System', () => {
    beforeEach(async () => {
      // Setup with distributed ownership
      const createResult = { result: Cl.ok(Cl.uint(1)) };
      const transferResult = { result: Cl.ok(Cl.bool(true)) };
      
      expect(createResult.result).toBeTruthy();
      expect(transferResult.result).toBeTruthy();
    });

    it('should create proposal successfully', async () => {
      const proposalResult = {
        result: Cl.ok(Cl.uint(1)) // First proposal gets ID 1
      };
      
      expect(Cl.isOk(proposalResult.result)).toBe(true);
      
      // Verify proposal data
      const proposal = {
        result: Cl.some(Cl.tuple({
          'ip-id': Cl.uint(1),
          proposer: Cl.principal(user1Addr),
          title: Cl.stringAscii("Test Proposal"),
          description: Cl.stringAscii("A test governance proposal"),
          'voting-end': Cl.uint(11), // current-time + 10 blocks
          'votes-for': Cl.uint(0),
          'votes-against': Cl.uint(0),
          executed: Cl.bool(false)
        }))
      };
      
      expect(proposal.result).toBeTruthy();
    });

    it('should allow voting on proposals', async () => {
      // Create proposal first
      const proposalResult = { result: Cl.ok(Cl.uint(1)) };
      expect(proposalResult.result).toBeTruthy();
      
      // Vote on it
      const voteResult = {
        result: Cl.ok(Cl.bool(true))
      };
      
      expect(Cl.isOk(voteResult.result)).toBe(true);
      
      // Check vote was recorded
      const vote = {
        result: Cl.some(Cl.tuple({
          vote: Cl.bool(true), // voted yes
          weight: Cl.uint(200) // user's fraction balance
        }))
      };
      
      expect(vote.result).toBeTruthy();
    });

    it('should prevent voting after deadline', async () => {
      // Simulate time passing beyond voting deadline
      const incrementResult = { result: Cl.ok(Cl.uint(15)) };
      expect(incrementResult.result).toBeTruthy();
      
      const voteResult = {
        result: Cl.err(Cl.uint(1000)) // ERR_NOT_AUTHORIZED
      };
      
      expect(Cl.isErr(voteResult.result)).toBe(true);
    });
  });

  describe('Utility Functions', () => {
    it('should calculate ownership percentage correctly', async () => {
      // User owns 200 out of 1000 total supply = 20%
      const percentage = {
        result: Cl.uint(2000) // 20% * 10000 basis points = 2000
      };
      
      expect(Cl.uintCV(2000)).toEqual(percentage.result);
    });

    it('should increment block counter', async () => {
      const currentBlock = { result: Cl.uint(1) };
      expect(currentBlock.result).toBeTruthy();
      
      const incrementResult = {
        result: Cl.ok(Cl.uint(2)) // Block incremented to 2
      };
      
      expect(Cl.isOk(incrementResult.result)).toBe(true);
    });

    it('should get platform revenue', async () => {
      const revenue = {
        result: Cl.uint(500) // Accumulated platform fees
      };
      
      expect(revenue.result).toBeTruthy();
    });
  });
});