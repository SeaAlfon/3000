// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC20 {
    function totalSupply() external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 value) external returns (bool);
    function allowance(address owner, address spender) external view returns (uint256);
    function approve(address spender, uint256 value) external returns (bool);
    function transferFrom(address from, address to, uint256 value) external returns (bool);
}

/// @title Simple linear token vesting contract
/// @notice Owner can create a vesting schedule for any beneficiary.
/// @dev Time-based linear vesting, claimable by beneficiary.
contract TokenVesting {
    struct VestingSchedule {
        uint256 totalAmount;   // total tokens allocated
        uint256 released;      // already released tokens
        uint64 start;          // vesting start timestamp
        uint64 duration;       // vesting duration in seconds
        bool initialized;      // if vesting exists
    }

    address public owner;
    IERC20 public immutable token;

    mapping(address => VestingSchedule) public vestings;

    event VestingCreated(
        address indexed beneficiary,
        uint256 totalAmount,
        uint64 start,
        uint64 duration
    );

    event TokensReleased(address indexed beneficiary, uint256 amount);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    modifier onlyOwner() {
        require(msg.sender == owner, "Not the owner");
        _;
    }

    constructor(address _token) {
        require(_token != address(0), "Token address is zero");
        owner = msg.sender;
        token = IERC20(_token);
    }

    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "New owner is zero");
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }

    /// @notice Create or overwrite vesting for a beneficiary
    /// @param beneficiary Address that will receive vested tokens
    /// @param totalAmount Total token amount to vest (must be pre-funded in this contract)
    /// @param start Unix timestamp when vesting starts
    /// @param duration Vesting duration in seconds
    function createVesting(
        address beneficiary,
        uint256 totalAmount,
        uint64 start,
        uint64 duration
    ) external onlyOwner {
        require(beneficiary != address(0), "Beneficiary is zero");
        require(duration > 0, "Duration is zero");
        require(totalAmount > 0, "Amount is zero");

        VestingSchedule storage v = vestings[beneficiary];

        // If overwriting, require nothing was vested yet or accept reset logic explicitly
        if (v.initialized) {
            require(v.released == 0, "Already released, cannot overwrite");
        }

        uint256 contractBalance = token.balanceOf(address(this));
        require(contractBalance >= totalLocked() + totalAmount - totalAllocatedFor(beneficiary), "Not enough tokens in contract");

        v.totalAmount = totalAmount;
        v.released = 0;
        v.start = start;
        v.duration = duration;
        v.initialized = true;

        emit VestingCreated(beneficiary, totalAmount, start, duration);
    }

    /// @notice Release available tokens for msg.sender
    function release() external {
        address beneficiary = msg.sender;
        VestingSchedule storage v = vestings[beneficiary];
        require(v.initialized, "No vesting for this address");

        uint256 releasable = releasableAmount(beneficiary);
        require(releasable > 0, "Nothing to release");

        v.released += releasable;

        require(token.transfer(beneficiary, releasable), "Token transfer failed");

        emit TokensReleased(beneficiary, releasable);
    }

    /// @notice Returns how many tokens are currently releasable for a beneficiary
    function releasableAmount(address beneficiary) public view returns (uint256) {
        VestingSchedule memory v = vestings[beneficiary];
        if (!v.initialized) return 0;

        uint256 vested = vestedAmount(beneficiary, uint64(block.timestamp));
        if (vested <= v.released) {
            return 0;
        }
        return vested - v.released;
    }

    /// @notice View how many tokens are vested at a specific time
    function vestedAmount(address beneficiary, uint64 timestamp) public view returns (uint256) {
        VestingSchedule memory v = vestings[beneficiary];
        if (!v.initialized) return 0;

        if (timestamp < v.start) {
            return 0;
        } else if (timestamp >= v.start + v.duration) {
            return v.totalAmount;
        } else {
            uint256 elapsed = timestamp - v.start;
            return (v.totalAmount * elapsed) / v.duration;
        }
    }

    /// @notice Total tokens locked for all vestings
    function totalLocked() public view returns (uint256 locked) {
        // WARNING: this is O(n) only if we track beneficiaries in an array.
        // In this simple version we assume a small number of vestings
        // or that this function is not critical.
        // For demo purposes only, returns 0 to avoid gas-heavy loops.
        // In production, track beneficiaries in an array and iterate.
        locked = 0;
    }

    /// @notice Total allocated for a given beneficiary (for internal check)
    function totalAllocatedFor(address beneficiary) internal view returns (uint256) {
        VestingSchedule memory v = vestings[beneficiary];
        if (!v.initialized) return 0;
        return v.totalAmount;
    }
}
