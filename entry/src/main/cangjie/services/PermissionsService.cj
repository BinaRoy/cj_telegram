package ohos_app_cangjie_entry.services

import kit.AbilityKit.*
import kit.PerformanceAnalysisKit.Hilog
import ohos.business_exception.BusinessException

/**
 * PermissionsService — 统一 OS 级权限管理
 *
 * 管理相机、麦克风、通讯录、位置、通知、相册等权限的检查与申请。
 * 复用 LocationService（位置）、ContactsHelperUtils（通讯录），不重复实现。
 *
 * 权限类型与 OHOS 权限映射:
 * - Camera: ohos.permission.CAMERA
 * - Microphone: ohos.permission.MICROPHONE
 * - Contacts: READ_CONTACTS + WRITE_CONTACTS (委托 ContactsHelperUtils)
 * - Location: APPROXIMATELY_LOCATION + LOCATION (委托 LocationService)
 * - PhotoLibrary: READ_IMAGEVIDEO + WRITE_IMAGEVIDEO
 * - Notifications: 通知能力由 NotificationManager 管理，本服务提供占位接口
 */

public enum PermissionType {
    | Camera
    | Microphone
    | Contacts
    | Location
    | PhotoLibrary
    | Notifications
}

public enum PermissionStatus {
    | Granted
    | Denied
    | NotRequested
    | Error
}

private var _permissionsServiceInstance: Option<PermissionsService> = None

public func getPermissionsService(): PermissionsService {
    match (_permissionsServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = PermissionsService()
            _permissionsServiceInstance = Some(inst)
            return inst
    }
}

public class PermissionsService {

    /**
     * 检查指定类型权限是否已授权
     */
    public func checkPermission(permType: PermissionType): Bool {
        match (permType) {
            case PermissionType.Camera => return this.checkCameraPermission()
            case PermissionType.Microphone => return this.checkMicrophonePermission()
            case PermissionType.Contacts => return getContactsHelperUtils().checkContactsPermission()
            case PermissionType.Location => return this.isLocationGranted()
            case PermissionType.PhotoLibrary => return this.checkPhotoLibraryPermission()
            case PermissionType.Notifications => return this.checkNotificationsPermission()
        }
    }

    /**
     * 请求指定类型权限
     * @param onResult true=已授权, false=用户拒绝或出错
     */
    public func requestPermission(permType: PermissionType, onResult: (Bool) -> Unit): Unit {
        match (permType) {
            case PermissionType.Camera => this.requestCameraPermission(onResult)
            case PermissionType.Microphone => this.requestMicrophonePermission(onResult)
            case PermissionType.Contacts => getContactsHelperUtils().requestContactsPermission(onResult)
            case PermissionType.Location => ensureLocationPermission(onResult)
            case PermissionType.PhotoLibrary => this.requestPhotoLibraryPermission(onResult)
            case PermissionType.Notifications => this.requestNotificationsPermission(onResult)
        }
    }

    /**
     * 检查权限，未授权则请求（一步完成）
     */
    public func ensurePermission(permType: PermissionType, onReady: (Bool) -> Unit): Unit {
        if (this.checkPermission(permType)) {
            onReady(true)
        } else {
            this.requestPermission(permType, onReady)
        }
    }

    // ==================== Camera ====================
    private func checkCameraPermission(): Bool {
        try {
            let atManager = AbilityAccessCtrl.createAtManager()
            let bundleInfo = BundleManager.getBundleInfoForSelf(BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION)
            let granted = atManager.checkAccessToken(bundleInfo.appInfo.accessTokenId, "ohos.permission.CAMERA")
            return granted == GrantStatus.PermissionGranted
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[PermissionsService] checkCamera error: ${e}")
            return false
        }
    }

    private func requestCameraPermission(onResult: (Bool) -> Unit): Unit {
        this.requestSinglePermission("ohos.permission.CAMERA", "Camera", onResult)
    }

    // ==================== Microphone ====================
    private func checkMicrophonePermission(): Bool {
        try {
            let atManager = AbilityAccessCtrl.createAtManager()
            let bundleInfo = BundleManager.getBundleInfoForSelf(BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION)
            let granted = atManager.checkAccessToken(bundleInfo.appInfo.accessTokenId, "ohos.permission.MICROPHONE")
            return granted == GrantStatus.PermissionGranted
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[PermissionsService] checkMicrophone error: ${e}")
            return false
        }
    }

    private func requestMicrophonePermission(onResult: (Bool) -> Unit): Unit {
        this.requestSinglePermission("ohos.permission.MICROPHONE", "Microphone", onResult)
    }

    // ==================== Location (委托 LocationService) ====================
    private func isLocationGranted(): Bool {
        match (checkLocationPermission()) {
            case LocationPermissionStatus.Granted => return true
            case _ => return false
        }
    }

    // ==================== PhotoLibrary ====================
    // 使用 WRITE_IMAGEVIDEO（已在 module.json5 声明），兼容读写相册
    private func checkPhotoLibraryPermission(): Bool {
        try {
            let atManager = AbilityAccessCtrl.createAtManager()
            let bundleInfo = BundleManager.getBundleInfoForSelf(BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION)
            let granted = atManager.checkAccessToken(bundleInfo.appInfo.accessTokenId, "ohos.permission.WRITE_IMAGEVIDEO") == GrantStatus.PermissionGranted
            return granted
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[PermissionsService] checkPhotoLibrary error: ${e}")
            return false
        }
    }

    private func requestPhotoLibraryPermission(onResult: (Bool) -> Unit): Unit {
        match (getGlobalAbilityContext()) {
            case Some(context) =>
                Hilog.info(0, "CjTelegram", "[PermissionsService] Requesting photo library permissions...")
                let atManager = AbilityAccessCtrl.createAtManager()
                let permissions: Array<String> = ["ohos.permission.WRITE_IMAGEVIDEO"]
                try {
                    atManager.requestPermissionsFromUser(
                        context,
                        permissions,
                        { errorCode: Option<BusinessException>, data: Option<PermissionRequestResult> =>
                            match (errorCode) {
                                case Some(e) =>
                                    Hilog.info(0, "CjTelegram", "[PermissionsService] PhotoLibrary request error: ${e.message}")
                                    onResult(false)
                                case _ =>
                                    match (data) {
                                        case Some(result) =>
                                            var allGranted = true
                                            for (i in 0..result.authResults.size) {
                                                if (result.authResults[i] != 0) {
                                                    allGranted = false
                                                }
                                            }
                                            onResult(allGranted)
                                        case _ =>
                                            Hilog.info(0, "CjTelegram", "[PermissionsService] PhotoLibrary request: no result")
                                            onResult(false)
                                    }
                            }
                        }
                    )
                } catch (e: BusinessException) {
                    Hilog.info(0, "CjTelegram", "[PermissionsService] PhotoLibrary BusinessException: ${e.message}")
                    onResult(false)
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[PermissionsService] PhotoLibrary Exception: ${e}")
                    onResult(false)
                }
            case _ =>
                Hilog.info(0, "CjTelegram", "[PermissionsService] No UIAbilityContext for PhotoLibrary")
                onResult(false)
        }
    }

    // ==================== Notifications ====================
    // 通知权限由 NotificationKit 管理，API 与 AbilityAccessCtrl 不同。
    // 占位实现：返回 false，后续可接入 kit.NotificationKit。
    private func checkNotificationsPermission(): Bool {
        return false
    }

    private func requestNotificationsPermission(onResult: (Bool) -> Unit): Unit {
        Hilog.info(0, "CjTelegram", "[PermissionsService] Notifications: use system settings to enable")
        onResult(false)
    }

    // ==================== 通用单权限请求 ====================
    private func requestSinglePermission(perm: String, label: String, onResult: (Bool) -> Unit): Unit {
        match (getGlobalAbilityContext()) {
            case Some(context) =>
                Hilog.info(0, "CjTelegram", "[PermissionsService] Requesting ${label} permission...")
                let atManager = AbilityAccessCtrl.createAtManager()
                let permissions: Array<String> = [perm]
                try {
                    atManager.requestPermissionsFromUser(
                        context,
                        permissions,
                        { errorCode: Option<BusinessException>, data: Option<PermissionRequestResult> =>
                            match (errorCode) {
                                case Some(e) =>
                                    Hilog.info(0, "CjTelegram", "[PermissionsService] ${label} request error: ${e.message}")
                                    onResult(false)
                                case _ =>
                                    match (data) {
                                        case Some(result) =>
                                            var granted = false
                                            for (i in 0..result.authResults.size) {
                                                if (result.authResults[i] == 0) {
                                                    granted = true
                                                }
                                            }
                                            onResult(granted)
                                        case _ =>
                                            Hilog.info(0, "CjTelegram", "[PermissionsService] ${label} request: no result")
                                            onResult(false)
                                    }
                            }
                        }
                    )
                } catch (e: BusinessException) {
                    Hilog.info(0, "CjTelegram", "[PermissionsService] ${label} BusinessException: ${e.message}")
                    onResult(false)
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[PermissionsService] ${label} Exception: ${e}")
                    onResult(false)
                }
            case _ =>
                Hilog.info(0, "CjTelegram", "[PermissionsService] No UIAbilityContext for ${label}")
                onResult(false)
        }
    }
}
