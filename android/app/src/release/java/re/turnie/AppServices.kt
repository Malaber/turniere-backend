package re.turnie

import android.content.Context

object AppServices {
    const val playerFeatures = false
    fun storage(key: String) = key
    fun localized(base: Context) = base
    fun create(context: Context, server: Server): Api {
        require(server == Server.Live)
        // Clear any local credential left by the preceding internal build. No sign-in
        // or player mutation is available on the Play track until intentionally enabled.
        DeviceVault(context, Server.Live).session = null
        return ViewerApi(RailsApi(Server.Live, object : SessionVault {
            override var session: Session? = null
        }))
    }
}
