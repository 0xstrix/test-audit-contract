// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/// @title Counter - A minimal contract for audit testing
contract Counter {
    uint256 public count;
    address public owner;

    event CountChanged(uint256 newCount);
    event OwnerChanged(address newOwner);

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    constructor() {
        owner = msg.sender;
    }

    function increment() external {
        count++;
        emit CountChanged(count);
    }

    /// @notice Intentional underflow risk for auditor to catch
    function decrement() external {
        count--;
        emit CountChanged(count);
    }

    /// @notice Missing zero-address check — another finding for the auditor
    function setOwner(address newOwner) external onlyOwner {
        owner = newOwner;
        emit OwnerChanged(newOwner);
    }

    /// @notice Unrestricted — anyone can reset
    function reset() external {
        count = 0;
        emit CountChanged(0);
    }
}
