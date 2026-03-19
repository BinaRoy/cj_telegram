package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog

/**
 * DeviceLocationManagerService — 设备位置管理服务 (Phase DLMGR)
 *
 * 对应 iOS DeviceLocationManager.swift，管理设备 GPS 位置，用于附近的人、实时位置分享等功能。
 *
 * 功能:
 * - 封装 HarmonyOS LocationKit API（通过 LocationService）
 * - 一次性定位 requestLocation()
 * - 连续定位 startContinuousLocation() / stopLocation()（DEFERRED）
 * - 权限检查
 * - 缓存最近已知位置
 * - 精度级别（high=附近的人，low=通用）
 */
public enum LocationAccuracyLevel {
    | High   // 高精度，用于附近的人
    | Low    // 低精度，用于通用场景
}

private var _deviceLocationManagerServiceInstance: Option<DeviceLocationManagerService> = None

public func getDeviceLocationManagerService(): DeviceLocationManagerService {
    match (_deviceLocationManagerServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = DeviceLocationManagerService()
            _deviceLocationManagerServiceInstance = Some(inst)
            return inst
    }
}

public class DeviceLocationManagerService {

    // 缓存最近已知位置
    private var _lastKnownLocation: Option<LocationResult> = None

    /**
     * 检查位置权限是否已授权
     */
    public func isAuthorized(): Bool {
        let status = checkLocationPermission()
        match (status) {
            case LocationPermissionStatus.Granted => return true
            case _ => return false
        }
    }

    /**
     * 请求位置权限（若未授权则弹窗申请）
     * @param onResult true=已授权, false=用户拒绝
     */
    public func requestPermission(onResult: (Bool) -> Unit): Unit {
        ensureLocationPermission(onResult)
    }

    /**
     * 一次性获取当前位置
     * 需要先确保有位置权限（调用 requestPermission）
     * 成功后更新缓存
     *
     * @param accuracyLevel 精度级别（high=附近的人，low=通用）
     *                      当前 GeoLocationManager.getCurrentLocation 无精度参数，此参数预留
     * @return LocationResult 包含 GPS 坐标和精度
     */
    public func requestLocation(accuracyLevel: LocationAccuracyLevel): LocationResult {
        let result = getCurrentDeviceLocation()
        if (result.success) {
            this._lastKnownLocation = Some(result)
            Hilog.info(0, "CjTelegram", "[DeviceLocationManager] requestLocation cached: lat=${result.latitude}, lng=${result.longitude}")
        }
        return result
    }

    /**
     * 获取缓存的最近已知位置
     * @return Some(LocationResult) 若有缓存，否则 None
     */
    public func getLastKnownLocation(): Option<LocationResult> {
        return this._lastKnownLocation
    }

    /**
     * 开始连续定位（用于实时位置分享等）
     * DEFERRED: HarmonyOS LocationKit 连续定位 API（如 GeoLocationManager.startLocating）仓颉绑定未验证
     *
     * @param accuracyLevel 精度级别
     * @param onUpdate 位置更新回调
     * @return true=已启动, false=启动失败
     */
    public func startContinuousLocation(
        accuracyLevel: LocationAccuracyLevel,
        onUpdate: (LocationResult) -> Unit
    ): Bool {
        // DEFERRED: GeoLocationManager.startLocating / onLocationChange 仓颉绑定未验证，暂用一次性定位模拟
        Hilog.info(0, "CjTelegram", "[DeviceLocationManager] startContinuousLocation DEFERRED: continuous API not verified")
        let result = this.requestLocation(accuracyLevel)
        if (result.success) {
            onUpdate(result)
        }
        return result.success
    }

    /**
     * 停止连续定位
     * DEFERRED: 与 startContinuousLocation 配对，需连续定位 API 可用后实现
     */
    public func stopLocation(): Unit {
        // DEFERRED: GeoLocationManager.stopLocating 仓颉绑定未验证
        Hilog.info(0, "CjTelegram", "[DeviceLocationManager] stopLocation DEFERRED: continuous API not verified")
    }

    /**
     * 设置缓存的最近位置（供外部如 PeersNearby 更新后同步）
     */
    public func setLastKnownLocation(lat: Float64, lng: Float64): Unit {
        let result = LocationResult(lat, lng)
        result.accuracy = 0.0
        this._lastKnownLocation = Some(result)
    }
}
