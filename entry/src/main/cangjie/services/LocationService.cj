package ohos_app_cangjie_entry.services

import kit.AbilityKit.*
import kit.LocationKit.*
import kit.PerformanceAnalysisKit.Hilog
import ohos.business_exception.BusinessException

/**
 * LocationService — 位置服务 (Phase LOC)
 * 
 * LOC-1: 位置权限检查与动态申请
 * LOC-2: GPS 定位 + 反向地理编码（待 LocationKit 集成）
 * 
 * 权限要求:
 * - ohos.permission.APPROXIMATELY_LOCATION（模糊位置）
 * - ohos.permission.LOCATION（精确位置）
 */

// 权限状态枚举
public enum LocationPermissionStatus {
    | Granted
    | Denied
    | NotRequested
    | Error
}

// 定位结果数据类
public class LocationResult {
    public var success: Bool = false
    public var latitude: Float64 = 0.0
    public var longitude: Float64 = 0.0
    public var altitude: Float64 = 0.0
    public var accuracy: Float64 = 0.0
    public var addressName: String = ""
    public var errorMessage: String = ""

    public init() {}

    public init(lat: Float64, lng: Float64) {
        this.success = true
        this.latitude = lat
        this.longitude = lng
    }
}

// ==================== 权限管理 (LOC-1) ====================

/**
 * 检查位置权限是否已授权
 */
public func checkLocationPermission(): LocationPermissionStatus {
    try {
        let atManager = AbilityAccessCtrl.createAtManager()
        let bundleInfo = BundleManager.getBundleInfoForSelf(BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION)
        let tokenID = bundleInfo.appInfo.accessTokenId

        let approxGranted = atManager.checkAccessToken(tokenID, "ohos.permission.APPROXIMATELY_LOCATION")
        if (approxGranted == GrantStatus.PermissionGranted) {
            Hilog.info(0, "CjTelegram", "[LocationService] APPROXIMATELY_LOCATION granted")
            let preciseGranted = atManager.checkAccessToken(tokenID, "ohos.permission.LOCATION")
            if (preciseGranted == GrantStatus.PermissionGranted) {
                Hilog.info(0, "CjTelegram", "[LocationService] LOCATION (precise) granted")
            }
            return LocationPermissionStatus.Granted
        } else {
            Hilog.info(0, "CjTelegram", "[LocationService] APPROXIMATELY_LOCATION not granted")
            return LocationPermissionStatus.Denied
        }
    } catch (e: BusinessException) {
        Hilog.info(0, "CjTelegram", "[LocationService] checkPermission BusinessException: ${e.message}")
        return LocationPermissionStatus.Error
    } catch (e: Exception) {
        Hilog.info(0, "CjTelegram", "[LocationService] checkPermission Exception: ${e}")
        return LocationPermissionStatus.Error
    }
}

/**
 * 动态申请位置权限
 * @param onResult 授权结果回调: true=已授权, false=用户拒绝
 */
public func requestLocationPermission(onResult: (Bool) -> Unit): Unit {
    match (getGlobalAbilityContext()) {
        case Some(context) =>
            Hilog.info(0, "CjTelegram", "[LocationService] Requesting location permissions...")
            let atManager = AbilityAccessCtrl.createAtManager()
            let permissions: Array<String> = [
                "ohos.permission.APPROXIMATELY_LOCATION",
                "ohos.permission.LOCATION"
            ]
            try {
                atManager.requestPermissionsFromUser(
                    context,
                    permissions,
                    { errorCode: Option<BusinessException>, data: Option<PermissionRequestResult> =>
                        match (errorCode) {
                            case Some(e) =>
                                Hilog.info(0, "CjTelegram", "[LocationService] requestPermission error: ${e.message}")
                                onResult(false)
                            case _ =>
                                match (data) {
                                    case Some(result) =>
                                        var approxGranted = false
                                        for (i in 0..result.authResults.size) {
                                            if (result.authResults[i] == 0) {
                                                Hilog.info(0, "CjTelegram", "[LocationService] Granted: ${result.permissions[i]}")
                                                if (result.permissions[i] == "ohos.permission.APPROXIMATELY_LOCATION") {
                                                    approxGranted = true
                                                }
                                            } else {
                                                Hilog.info(0, "CjTelegram", "[LocationService] Denied: ${result.permissions[i]}")
                                            }
                                        }
                                        onResult(approxGranted)
                                    case _ =>
                                        Hilog.info(0, "CjTelegram", "[LocationService] requestPermission: no result")
                                        onResult(false)
                                }
                        }
                    }
                )
            } catch (e: BusinessException) {
                Hilog.info(0, "CjTelegram", "[LocationService] requestPermission BusinessException: ${e.message}")
                onResult(false)
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[LocationService] requestPermission Exception: ${e}")
                onResult(false)
            }
        case _ =>
            Hilog.info(0, "CjTelegram", "[LocationService] No UIAbilityContext, cannot request permission")
            onResult(false)
    }
}

/**
 * 检查权限并在需要时自动申请（一步完成）
 * @param onReady true=可以定位, false=无权限
 */
public func ensureLocationPermission(onReady: (Bool) -> Unit): Unit {
    let status = checkLocationPermission()
    match (status) {
        case LocationPermissionStatus.Granted =>
            onReady(true)
        case _ =>
            requestLocationPermission(onReady)
    }
}

// ==================== GPS 定位 (LOC-2) ====================

/**
 * 获取当前位置（一次性定位）
 * 需要先确保有位置权限（调用 ensureLocationPermission）
 * 
 * @return LocationResult 包含 GPS 坐标和精度
 */
public func getCurrentDeviceLocation(): LocationResult {
    let result = LocationResult()
    try {
        let location = GeoLocationManager.getCurrentLocation()
        result.success = true
        result.latitude = location.latitude
        result.longitude = location.longitude
        result.altitude = location.altitude
        result.accuracy = Float64(location.accuracy)
        let latStr = "${result.latitude}"
        let lngStr = "${result.longitude}"
        let accStr = "${result.accuracy}"
        Hilog.info(0, "CjTelegram", "[LocationService] GPS: lat=" + latStr + ", lng=" + lngStr + ", acc=" + accStr + "m")
    } catch (e: BusinessException) {
        result.errorMessage = "定位失败: " + e.message
        Hilog.info(0, "CjTelegram", "[LocationService] getCurrentLocation BusinessException: " + e.message)
    } catch (e: Exception) {
        result.errorMessage = "定位异常"
        Hilog.info(0, "CjTelegram", "[LocationService] getCurrentLocation Exception")
    }
    return result
}

/**
 * 坐标格式化为可读字符串
 * 
 * @param lat 纬度
 * @param lng 经度
 * @return "lat, lng" 格式字符串（截取前8字符）
 */
public func formatCoordinates(lat: Float64, lng: Float64): String {
    let latStr = "${lat}"
    let lngStr = "${lng}"
    let shortLat = if (latStr.size > 8) { latStr[0..8] } else { latStr }
    let shortLng = if (lngStr.size > 8) { lngStr[0..8] } else { lngStr }
    return shortLat + ", " + shortLng
}

/**
 * 完整定位流程：获取坐标 + 格式化地名
 * 
 * @return LocationResult 包含坐标和格式化地名
 */
public func getLocationWithAddress(): LocationResult {
    let result = getCurrentDeviceLocation()
    if (result.success) {
        result.addressName = formatCoordinates(result.latitude, result.longitude)
    }
    return result
}
