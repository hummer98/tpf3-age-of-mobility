-- A company permit key of the retired prospection_cooldown (decision
-- D-20261119-07 dropped vanilla's prospecting; core/retired.lua). Kept
-- only for saves made while that feature was on: their company state
-- still names this key (consumedPermits, and the permitKey of a
-- prospection under way), and vanilla's company script looks every such
-- name up again each update (company_static_util.getPermitKeyDesc). Found,
-- with a cooldown, the old uses run out after 5 years (5 * 4 * 365.25 game
-- seconds, as permitKeys/marketing.res writes it) and the entry leaves the
-- save. No ranks: nothing counts against it any more.
function data()
	return {
		type = "company_permit_key",
		data = {
			name = _("Prospecting"),
			rankAndPermits = {},
			cooldownInSeconds = 5 * 4 * 365.25,
		},
	}
end
