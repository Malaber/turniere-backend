package re.turnie

import android.content.Context

object AppServices {
    fun storage(key: String) = key
    fun localized(base: Context) = base
    fun create(context: Context, server: Server): Api {
        require(server == Server.Live)
        return RailsApi(Server.Live, DeviceVault(context, Server.Live))
    }
}
