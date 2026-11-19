# Restore calibration without experimental line optimization

18speed/gear observed-force bins and11geometry challenges remain in reports/model_calibration/capability.json. They were not deleted by rollback. They are observational lower bounds/candidates, not automatic grip increases or speed floors.

Restored nativeCoastPlanner require/reset/decision integration onto archived8:04 source and mission delivery of coast_calibration.json, checked against actual model/config. Third gear40–45m/s uses.78596m/s^2 conservative resistance only when no recent valid live measurement exists. No extrapolation. Native stops/traffic/obstacles/slip/preview guards retained. Native power requests unchanged. This calibration needs coast-decision integration to affect brake-versus-lift selection; that integration is restored.

NativeLinePlanner is absent from active nativeAi source; no optimizer-enable mission command. Experimental force-axis/line/stronger-taper changes were not restored. Six checks passed: calibration, coast forecast, native source/solver, governor, sampler, acceleration profile. Fresh vehicle/mission load required; no live-controller hot swap or new lap validation. Baseline copies preserved here.
