// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC20 {
    function transfer(address to, uint256 value) external returns (bool);
    function transferFrom(address from, address to, uint256 value) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

/// @title Linear Token Vesting (Simple)
/// @notice Owner sets vesting schedules, beneficiary claims vested tokens.
contract TokenVesting {
    struct Vesting {
        uint256 totalAmount;   // total tokens allocated
        uint256 released;      // already claimed tokens
        uint64 start;          // vesting start time (unix)
        uint64 duration;       // duration in seconds
        bool initialized;      // is vesting created
    }

    address public owner;
    IERC20 public immutable token;

    mapping(address => Vesting) public vestings;

    event VestingCreated(address indexed beneficiary, uint256 totalAmount, uint64 start, uint64 duration);
    event TokensReleased(address indexed beneficiary, uint256 amount);

    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }

    constructor(address _token) {
        require(_token != address(0), "Token address zero");
        owner = msg.sender;
        token = IERC20(_token);
    }

    /// @notice Create vesting schedule
    function createVesting(
        address beneficiary,
        uint256 totalAmount,
        uint64 start,
        uint64 duration
    ) external onlyOwner {
        require(beneficiary != address(0), "Zero address");
        require(totalAmount > 0, "Zero amount");
        require(duration > 0, "Zero duration");

        Vesting storage v = vestings[beneficiary];
        require(!v.initialized, "Already exists");

        v.totalAmount = totalAmount;
        v.released = 0;
        v.start = start;
        v.duration = duration;
        v.initialized = true;

        emit VestingCreated(beneficiary, totalAmount, start, duration);

        // Owner must send tokens to contract manually via ERC20.transfer() before claims
    }

    /// @notice Claim vested tokens
    function release() external {
        Vesting storage v = vestings[msg.sender];
        require(v.initialized, "No vesting");

        uint256 vested = vestedAmount(msg.sender, uint64(block.timestamp));
        uint256 releasable = vested - v.released;

        require(releasable > 0, "Nothing to claim");

        v.released += releasable;

        require(token.transfer(msg.sender, releasable), "Transfer failed");

        emit TokensReleased(msg.sender, releasable);
    }

    /// @notice View vested tokens for beneficiary at any timestamp
    function vestedAmount(address beneficiary, uint64 timestamp) public view returns (uint256) {
        Vesting memory v = vestings[beneficiary];

        if (!v.initialized) return 0;

        if (timestamp < v.start) {
            return 0;
        } 
        if (timestamp >= v.start + v.duration) {
            return v.totalAmount;
        }

        uint256 elapsed = timestamp - v.start;
        return (v.totalAmount * elapsed) / v.duration;
    }
}
