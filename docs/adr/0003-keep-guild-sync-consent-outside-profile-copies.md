# Keep Guild Sync consent outside Profile copies

AceDB copies all Profile contents into the current Profile. An approval saved there with a Profile name could travel to another Profile and back, restoring consent after the player revoked it. The original owner of such a grant cannot be verified.

Guild Sync records explicit approvals in AceDB’s global data by list, Profile and guild. Applying a Profile discards its legacy approvals. Copy and reset clear every approval for the destination before applying its settings. Deletion clears the named Profile’s approvals. Switching Profiles and disabling a feature leave approvals intact.

This decision preserves [Kill List withdrawal](0001-scope-kill-list-sharing-to-profile-and-guild.md) and [Blacklist retention](0002-retain-blacklist-contributions-when-sync-pauses.md). See the [simulated guild checks](../../tests/guild_sync_consent.lua).
