const { expect } = require("chai");
const hre = require("hardhat");
const ethers = hre.ethers;

describe("CCNCarnival2025", function () {
  let carnival, owner, stallOwner, user;

  beforeEach(async function () {
    [owner, stallOwner, user] = await ethers.getSigners();
    const Contract = await ethers.getContractFactory("CCNCarnival2025");
    carnival = await Contract.deploy();
  });

  it("should allow a stall owner to register a stall", async function () {
    await carnival.connect(stallOwner).registerStall("Takoyaki Stall", 2);
    const stall = await carnival.stalls(stallOwner.address);
    expect(stall.isRegistered).to.be.true;
    expect(stall.name.toLowerCase()).to.equal("takoyaki stall");
  });

  it("should not allow duplicate stall registration", async function () {
    await carnival.connect(stallOwner).registerStall("Takoyaki Stall", 1);
    await expect(
      carnival.connect(stallOwner).registerStall("Takoyaki Stall", 0)
    ).to.be.revertedWith("Registration failed: You have already registered a stall.");
  });

  it("should allow admin to approve stall", async function () {
    await carnival.connect(stallOwner).registerStall("Ice Cream Stall", 0);
    await carnival.connect(owner).approveStall(stallOwner.address);
    const stall = await carnival.stalls(stallOwner.address);
    expect(stall.isApproved).to.be.true;
  });

  it("should allow public users to make payment to a registered and approved stall", async function () {
    await carnival.connect(stallOwner).registerStall("Waffle Stall", 1);
    await carnival.connect(owner).approveStall(stallOwner.address);

    const paymentAmount = ethers.parseEther("1.0"); // Changed from ethers.utils.parseEther
    const tx = await carnival.connect(user).makePayment(stallOwner.address, {
      value: paymentAmount,
    });
    await tx.wait();

    const stall = await carnival.stalls(stallOwner.address);
    expect(stall.balance).to.equal(paymentAmount);
  });

  it("should not allow payment to unapproved stall", async function () {
    await carnival.connect(stallOwner).registerStall("Sushi Stall", 0);

    await expect(
      carnival.connect(user).makePayment(stallOwner.address, {
        value: ethers.parseEther("1.0"), // Changed from ethers.utils.parseEther
      })
    ).to.be.revertedWith("Stall not approved by admin.");
  });

  it("should allow stall owner to issue refund", async function () {
    await carnival.connect(stallOwner).registerStall("Ramen Stall", 2);
    await carnival.connect(owner).approveStall(stallOwner.address);

    const payment = ethers.parseEther("2.0"); // Changed from ethers.utils.parseEther
    const refund = ethers.parseEther("1.0"); // Changed from ethers.utils.parseEther

    const paymentTx = await carnival.connect(user).makePayment(stallOwner.address, {
      value: payment,
    });
    await paymentTx.wait();

    const refundTx = await carnival.connect(stallOwner).issueRefund(user.address, refund);
    await refundTx.wait();

    const stall = await carnival.stalls(stallOwner.address);
    expect(stall.balance).to.equal(payment - refund); // Changed from .sub to simple subtraction
  });

  it("should allow stall owner to withdraw earnings", async function () {
    await carnival.connect(stallOwner).registerStall("Burger Stall", 1);
    await carnival.connect(owner).approveStall(stallOwner.address);

    const payment = ethers.parseEther("1.5"); // Changed from ethers.utils.parseEther
    const paymentTx = await carnival.connect(user).makePayment(stallOwner.address, {
      value: payment,
    });
    await paymentTx.wait();

    const before = await ethers.provider.getBalance(stallOwner.address);
    const tx = await carnival.connect(stallOwner).withdrawEarnings();
    const receipt = await tx.wait();
    const gasUsed = receipt.gasUsed * tx.gasPrice; // Changed from .mul to simple multiplication

    const after = await ethers.provider.getBalance(stallOwner.address);
    const stall = await carnival.stalls(stallOwner.address);

    expect(stall.balance).to.equal(0);
    expect(after).to.be.closeTo(before + payment - gasUsed, ethers.parseEther("0.01")); // Changed math operations
  });
});