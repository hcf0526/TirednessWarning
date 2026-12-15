<script setup>
import { onBeforeUnmount, onMounted, reactive, ref } from 'vue'
import { ElMessage } from 'element-plus'
import { useMonitorCenter } from '@/views/alert/useMonitorCenter'

const {
  DEVICE_OPTIONS,
  CAMERA_OPTIONS,
  initMonitorCenter,
  useMonitorCenterPage,
  addDevice,
  updateDevice,
  removeDevice,
  addCamera,
  updateCamera,
  removeCamera
} = useMonitorCenter()

useMonitorCenterPage()
void initMonitorCenter()

const eegForm = reactive({
  value: null,
  name: '',
  transport: 'wifi',
  baseUrl: '',
  port: '',
  baud: 460800
})
const eegHealth = reactive({})
const cameraHealth = ref({})
const tabletRelay = ref(false)
const cameraApi = '/face-api/faceDetectService/cameras'
const preview = reactive({ url: '', open: false, loading: false, token: '' })
let previewTimer
let disposed = false
let healthTimer = null

const cameraForm = reactive({
  id: '',
  originalId: '',
  name: '',
  sourceType: 'local',
  deviceIndex: 0,
  rtspUrl: '',
  streamName: ''
})

function resetEegForm() {
  eegForm.value = null
  eegForm.name = ''
  eegForm.transport = 'wifi'
  eegForm.baseUrl = ''
  eegForm.port = ''
  eegForm.baud = 460800
}

function resetCameraForm() {
  cameraForm.id = ''
  cameraForm.originalId = ''
  cameraForm.name = ''
  cameraForm.sourceType = 'local'
  cameraForm.deviceIndex = 0
  cameraForm.rtspUrl = ''
  cameraForm.streamName = ''
}

async function submitEegForm() {
  if (!eegForm.name) {
    ElMessage.warning('请先填写脑电设备名称')
    return
  }
  if (eegForm.transport === 'wifi') {
    eegForm.baseUrl = normalizeDeviceUrl(eegForm.baseUrl)
    eegForm.port = ''
    if (!isValidDeviceUrl(eegForm.baseUrl)) {
      ElMessage.warning('请填写有效的 HTTP 设备地址，例如 http://192.168.1.50')
      return
    }
  } else {
    eegForm.baseUrl = ''
    eegForm.port = String(eegForm.port || '').trim()
    eegForm.baud = Number.parseInt(eegForm.baud || 57600, 10) || 57600
    if (!eegForm.port) {
      ElMessage.warning('请填写串口号，例如 COM5')
      return
    }
  }


  try {
    if (eegForm.value != null) {
      await updateDevice({ ...eegForm })
      ElMessage.success('脑电设备已更新')
    } else {
      await addDevice({ ...eegForm })
      ElMessage.success('脑电设备已添加')
    }
    resetEegForm()
  } catch (error) {
    ElMessage.error('脑电设备保存失败，请确认 EEG 服务已启动')
  }
}

async function submitCameraForm() {
  if (!cameraForm.id) {
    ElMessage.warning('请填写摄像头通道')
    return
  }
  if (!cameraForm.name) {
    ElMessage.warning('请填写摄像头名称')
    return
  }
  if (cameraForm.sourceType === 'rtsp' && !cameraForm.rtspUrl) {
    ElMessage.warning('请填写 RTSP 地址')
    return
  }
  if (hasLocalCameraIndexConflict()) {
    ElMessage.warning(`本机摄像头索引 ${cameraForm.deviceIndex} 已被其他通道使用`)
    return
  }

  const payload = {
    id: cameraForm.id,
    name: cameraForm.name,
    sourceType: cameraForm.sourceType,
    deviceIndex: cameraForm.deviceIndex,
    rtspUrl: cameraForm.sourceType === 'rtsp' ? cameraForm.rtspUrl : '',
    streamName: cameraForm.streamName || cameraForm.id
  }

  try {
    if (cameraForm.originalId) {
      if (cameraForm.originalId !== cameraForm.id) {
        await removeCamera(cameraForm.originalId)
        await addCamera(payload)
      } else {
        await updateCamera(payload)
      }
      ElMessage.success('摄像头设备已更新')
    } else {
      await addCamera(payload)
      ElMessage.success('摄像头设备已添加')
    }
    resetCameraForm()
  } catch (error) {
    ElMessage.error('摄像头设备保存失败，请确认 face-service 已启动')
  }
}

function hasLocalCameraIndexConflict() {
  if (cameraForm.sourceType !== 'local') return false
  const currentId = cameraForm.originalId || cameraForm.id
  const currentIndex = Number(cameraForm.deviceIndex ?? 0)
  return CAMERA_OPTIONS.some((camera) => (
    camera.id !== currentId
    && isLocalCamera(camera)
    && Number(camera.deviceIndex ?? 0) === currentIndex
  ))
}

function editEegRow(row) {
  eegForm.value = row.value
  eegForm.name = row.name
  eegForm.transport = row.transport || (row.port ? 'serial' : 'wifi')
  eegForm.baseUrl = row.baseUrl || ''
  eegForm.port = row.port || ''
  eegForm.baud = row.baud || 57600
}

function isValidDeviceUrl(value) {
  try {
    const url = new URL(String(value || '').trim())
    return ['http:', 'https:'].includes(url.protocol) && Boolean(url.host)
  } catch {
    return false
  }
}

function normalizeDeviceUrl(value) {
  const input = String(value || '').trim().replace(/\/+$/, '')
  return input && !input.includes('://') ? `http://${input}` : input
}

function getEegConnectionText(row) {
  return row.transport === 'serial' ? `${row.port || '--'} / ${row.baud || 57600}` : (row.baseUrl || '--')
}

function formatLastSuccess(value) {
  if (!value) return '--'
  const date = new Date(value)
  return Number.isNaN(date.getTime()) ? '--' : date.toLocaleTimeString('zh-CN', { hour12: false })
}

function deviceRuntime(row) {
  return eegHealth[row.value] || {}
}

function deviceStatusMeta(row) {
  const runtime = deviceRuntime(row)
  const status = runtime.status || 'connecting'
  if (status === 'online' && runtime.last_success_at) return { text: '采集中', type: 'success' }
  if (status === 'no_contact') return { text: '等待佩戴', type: 'warning' }
  if (status === 'poor_signal') return { text: '信号较弱', type: 'warning' }
  if (status === 'connecting') return { text: '连接中', type: 'warning' }
  if (status === 'offline') return { text: '设备离线', type: 'info' }
  if (status === 'error') return { text: '协议错误', type: 'danger' }
  return { text: '等待采集', type: 'info' }
}

function isTabletCamera(camera) {
  return camera.rtspUrl === 'rtsp://host.docker.internal:18554/win_cam'
}

function isLocalCamera(camera) {
  return camera.sourceType === 'local' || isTabletCamera(camera)
}

async function refreshCameras() {
  try {
    const response = await fetch(cameraApi + '/status', { cache: 'no-store' })
    if (!response.ok) throw new Error()
    const payload = await response.json()
    tabletRelay.value = Boolean(payload.tabletRelay)
    cameraHealth.value = Object.fromEntries(payload.data.map(item => [item.cameraId, item.status]))
  } catch {
    cameraHealth.value = {}
  }
}

function cameraStatus(row) {
  const status = cameraHealth.value[row.id]
  if (!status) return '未知'
  if (status === 'online') return '在线'
  if (status === 'model_offline') return '模型离线'
  if (['reconnecting', 'stream_ready', 'idle'].includes(status)) return '连接中'
  return '离线'
}

function releasePreview(token) {
  if (token) fetch(cameraApi + '/preview/' + encodeURIComponent(token), { method: 'DELETE', keepalive: true }).catch(() => {})
}

function closePreview() {
  clearTimeout(previewTimer)
  releasePreview(preview.token)
  Object.assign(preview, { open: false, url: '', token: '' })
}

async function testCamera(row) {
  if (preview.loading || preview.open) return
  if (row.sourceType === 'rtsp' && !/^rtsp:\/\//i.test(row.rtspUrl?.trim())) {
    ElMessage.warning('请填写有效的RTSP地址')
    return
  }
  preview.loading = true
  try {
    const saved = CAMERA_OPTIONS.find(item => isLocalCamera(row)
      ? isLocalCamera(item) && item.deviceIndex === row.deviceIndex
      : item.rtspUrl === row.rtspUrl)
    let stream = saved?.streamName
    if (!stream) {
      const response = await fetch(cameraApi + '/preview', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ sourceType: row.sourceType, deviceIndex: row.deviceIndex, rtspUrl: row.rtspUrl })
      })
      const result = await response.json()
      if (!response.ok || result.code !== 0 || !result.data) throw new Error()
      if (disposed) return releasePreview(result.data)
      preview.token = stream = result.data
      previewTimer = setTimeout(closePreview, 85000)
    }
    const base = import.meta.env.VITE_GO2RTC_BASE_URL || 'http://127.0.0.1:1984'
    preview.url = `${base}/stream.html?src=${encodeURIComponent(stream)}&mode=webrtc,mse`
    preview.open = true
  } catch {
    ElMessage.error('预览失败，请检查摄像头和视频地址')
  } finally {
    preview.loading = false
  }
}

async function refreshEegHealth() {
  try {
    const response = await fetch('/eeg/health', { cache: 'no-store' })
    if (!response.ok) return
    const payload = await response.json()
    Object.keys(eegHealth).forEach((key) => delete eegHealth[key])
    Object.entries(payload.workers || {}).forEach(([key, value]) => {
      eegHealth[key] = value
    })
  } catch {
    // Keep the last known device state while the EEG service restarts.
  }
}

async function probeEegDevice(row) {
  try {
    const response = await fetch(`/eeg/devices/${encodeURIComponent(row.value)}/probe`, { cache: 'no-store' })
    const payload = await response.json()
    if (!response.ok) throw new Error(payload.message || '连接失败')
    ElMessage.success(`设备连接正常：${payload.data?.deviceId || row.name}`)
    await refreshEegHealth()
  } catch (error) {
    ElMessage.error(`设备连接失败：${error.message || '请检查地址和同一 WiFi'}`)
  }
}

onMounted(() => {
  const refresh = () => { void refreshEegHealth(); void refreshCameras() }
  refresh()
  healthTimer = window.setInterval(refresh, 5000)
})

onBeforeUnmount(() => {
  disposed = true
  closePreview()
  if (healthTimer) window.clearInterval(healthTimer)
})

async function removeEegRow(row) {
  try {
    await removeDevice(row.value)
    if (eegForm.value === row.value) {
      resetEegForm()
    }
    ElMessage.success('脑电设备已删除')
  } catch (error) {
    ElMessage.error('脑电设备删除失败，请确认 EEG 服务已启动')
  }
}

function editCameraRow(row) {
  cameraForm.id = row.id
  cameraForm.originalId = row.id
  cameraForm.name = row.name
  cameraForm.sourceType = isLocalCamera(row) ? 'local' : 'rtsp'
  cameraForm.deviceIndex = row.deviceIndex ?? 0
  cameraForm.rtspUrl = isLocalCamera(row) ? '' : row.rtspUrl
  cameraForm.streamName = isTabletCamera(row) ? row.id : (row.streamName || row.id)
}

async function removeCameraRow(row) {
  try {
    await removeCamera(row.id)
    if (cameraForm.originalId === row.id) {
      resetCameraForm()
    }
    ElMessage.success('摄像头设备已删除')
  } catch (error) {
    ElMessage.error('摄像头设备删除失败，请确认 face-service 已启动')
  }
}
</script>

<template>
  <div class="manage-page">
    <section class="manage-hero">
      <div>
        <div class="hero-kicker">DEVICE</div>
        <h1>设备管理</h1>
      </div>
    </section>

    <section class="manage-grid">
      <article class="panel form-panel">
        <div class="panel-head">
          <h3>{{ eegForm.value != null ? '编辑脑电设备' : '新增脑电设备' }}</h3>
        </div>
        <div class="form-grid">
          <el-form-item label="脑电设备名称">
            <el-input v-model="eegForm.name" placeholder="例如：脑电 1" />
          </el-form-item>
          <el-form-item label="设备类型">
            <el-radio-group v-model="eegForm.transport">
              <el-radio-button label="wifi">WiFi 设备</el-radio-button>
              <el-radio-button label="serial">串口设备</el-radio-button>
            </el-radio-group>
          </el-form-item>
          <el-form-item v-if="eegForm.transport === 'wifi'" label="设备 IP / 地址">
            <el-input v-model="eegForm.baseUrl" placeholder="例如：http://192.168.1.50" />
          </el-form-item>
          <template v-else>
            <el-form-item label="脑电串口">
              <el-input v-model="eegForm.port" placeholder="例如：COM5" />
            </el-form-item>
            <el-form-item label="串口波特率">
              <el-input-number v-model="eegForm.baud" :min="1200" :step="1200" />
            </el-form-item>
          </template>
        </div>
        <el-alert
          v-if="eegForm.transport === 'serial'"
          class="eeg-usage-tip"
          type="info"
          :closable="false"
          title="新版 USB 透传固件使用 460800 波特率；旧设备请按原固件手动选择波特率。"
        />
        <el-alert
          v-else
          class="eeg-usage-tip"
          type="info"
          :closable="false"
          title="WiFi 设备需烧录项目固件，并在同一 2.4 GHz 局域网内配置设备 IP。"
        />
        <el-alert
          class="eeg-usage-tip"
          type="warning"
          :closable="false"
          title="采集前请用酒精清洁皮肤并保持静止。耳夹款：EEG 电极贴额头；三金属电极款：小端轻压头皮并微调至接触稳定。"
        />
        <div class="form-actions">
          <el-button type="primary" @click="submitEegForm">{{ eegForm.value != null ? '保存脑电设备' : '添加脑电设备' }}</el-button>
          <el-button @click="resetEegForm">重置</el-button>
        </div>
      </article>

      <article class="panel form-panel">
        <div class="panel-head">
          <h3>{{ cameraForm.originalId ? '编辑摄像头设备' : '新增摄像头设备' }}</h3>
        </div>
        <div class="form-grid">
          <el-form-item label="摄像头通道">
            <el-input v-model="cameraForm.id" :disabled="Boolean(cameraForm.originalId)" placeholder="例如：camera_001" />
          </el-form-item>
          <el-form-item label="摄像头名称">
            <el-input v-model="cameraForm.name" placeholder="例如：入口摄像头" />
          </el-form-item>
          <el-form-item label="摄像头来源">
            <el-select v-model="cameraForm.sourceType">
              <el-option label="本机摄像头" value="local" />
              <el-option label="RTSP 摄像头" value="rtsp" />
            </el-select>
          </el-form-item>
          <el-form-item v-if="cameraForm.sourceType === 'local'" label="设备索引">
            <span v-if="tabletRelay">自动识别前置摄像头</span>
            <el-input-number v-else v-model="cameraForm.deviceIndex" :min="0" :step="1" />
          </el-form-item>
          <el-form-item v-else label="RTSP 地址">
            <el-input v-model="cameraForm.rtspUrl" placeholder="rtsp://192.168.1.8:554/type=0&id=3" />
          </el-form-item>
          <el-form-item v-if="cameraForm.sourceType === 'rtsp'" label="go2rtc stream">
            <el-input v-model="cameraForm.streamName" placeholder="optional, default camera id" />
          </el-form-item>
        </div>
        <div class="form-actions">
          <el-button :loading="preview.loading" @click="testCamera(cameraForm)">测试连接</el-button>
          <el-button type="primary" @click="submitCameraForm">{{ cameraForm.originalId ? '保存摄像头' : '添加摄像头' }}</el-button>
          <el-button @click="resetCameraForm">重置</el-button>
        </div>
      </article>

      <article class="panel table-panel">
        <div class="panel-head">
          <h3>脑电设备列表</h3>
          <span class="count-chip">{{ DEVICE_OPTIONS.length }} 个</span>
        </div>
        <table v-if="DEVICE_OPTIONS.length" class="device-table eeg-table" aria-label="脑电设备列表">
          <thead>
            <tr>
              <th scope="col">WorkerId</th>
              <th scope="col">脑电设备名称</th>
              <th scope="col">设备地址</th>
              <th scope="col">状态</th>
              <th scope="col">WiFi RSSI</th>
              <th scope="col">最近数据</th>
              <th scope="col">丢点</th>
              <th scope="col">采样游标</th>
              <th scope="col">延迟(ms)</th>
              <th scope="col">操作</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="row in DEVICE_OPTIONS" :key="row.value">
              <td data-label="WorkerId">{{ row.value }}</td>
              <td data-label="脑电设备名称">{{ row.name }}</td>
              <td class="endpoint" data-label="设备地址">{{ getEegConnectionText(row) }}</td>
              <td data-label="状态"><el-tag :type="deviceStatusMeta(row).type">{{ deviceStatusMeta(row).text }}</el-tag></td>
              <td data-label="WiFi RSSI">{{ deviceRuntime(row).device_rssi ?? '--' }}</td>
              <td data-label="最近数据">{{ formatLastSuccess(deviceRuntime(row).last_success_at) }}</td>
              <td data-label="丢点">{{ deviceRuntime(row).dropped_sample_count ?? 0 }}</td>
              <td data-label="采样游标">{{ deviceRuntime(row).sample_cursor ?? '--' }}</td>
              <td data-label="延迟(ms)">{{ deviceRuntime(row).sample_lag_ms ?? '--' }}</td>
              <td class="actions">
                <div class="row-actions">
                  <el-button link type="success" @click="probeEegDevice(row)">测试连接</el-button>
                  <el-button link type="primary" @click="editEegRow(row)">编辑</el-button>
                  <el-button link type="danger" @click="removeEegRow(row)">删除</el-button>
                </div>
              </td>
            </tr>
          </tbody>
        </table>
        <p v-else class="table-empty">暂无脑电设备</p>
      </article>

      <article class="panel table-panel">
        <div class="panel-head">
          <h3>摄像头设备列表</h3>
          <span class="count-chip">{{ CAMERA_OPTIONS.length }} 个</span>
        </div>
        <table v-if="CAMERA_OPTIONS.length" class="device-table camera-table" aria-label="摄像头设备列表">
          <thead>
            <tr>
              <th scope="col">通道</th>
              <th scope="col">摄像头名称</th>
              <th scope="col">来源</th>
              <th scope="col">设备地址</th>
              <th scope="col">状态</th>
              <th scope="col">操作</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="row in CAMERA_OPTIONS" :key="row.id">
              <td data-label="通道">{{ row.id }}</td>
              <td data-label="摄像头名称">{{ row.name }}</td>
              <td data-label="来源">{{ isLocalCamera(row) ? '本机' : 'RTSP' }}</td>
              <td class="endpoint" data-label="设备地址">{{ isTabletCamera(row) ? '前置摄像头' : row.sourceType === 'local' ? `设备索引 ${row.deviceIndex}` : row.rtspUrl }}</td>
              <td data-label="状态"><el-tag :type="cameraStatus(row) === '在线' ? 'success' : 'info'">{{ cameraStatus(row) }}</el-tag></td>
              <td class="actions">
                <div class="row-actions">
                  <el-button link type="success" @click="testCamera(row)">测试连接</el-button>
                  <el-button link type="primary" @click="editCameraRow(row)">编辑</el-button>
                  <el-button link type="danger" @click="removeCameraRow(row)">删除</el-button>
                </div>
              </td>
            </tr>
          </tbody>
        </table>
        <p v-else class="table-empty">暂无摄像头设备</p>
      </article>
    </section>
    <el-dialog v-model="preview.open" title="摄像头预览" width="min(90vw, 800px)" append-to-body destroy-on-close @close="closePreview">
      <iframe v-if="preview.url" class="camera-preview" title="摄像头预览" :src="preview.url" allow="autoplay; fullscreen" allowfullscreen />
    </el-dialog>
  </div>
</template>

<style scoped>
.manage-page {
  box-sizing: border-box;
  width: 100%;
  min-height: 100%;
  padding: clamp(12px, 2vw, 24px);
  background:
    radial-gradient(circle at top left, rgba(15, 118, 110, 0.12), transparent 28%),
    linear-gradient(180deg, #f2f8f7 0%, #edf3f2 100%);
}

.manage-hero,
.panel {
  border-radius: 24px;
  background: rgba(255, 255, 255, 0.94);
  box-shadow: 0 18px 38px rgba(23, 70, 74, 0.08);
}

.manage-hero {
  padding: 28px;
}

.hero-kicker {
  font-size: 12px;
  letter-spacing: 0.16em;
  color: #0f766e;
}

.manage-hero h1 {
  margin: 10px 0 12px;
  color: #17384d;
}

.manage-hero p {
  margin: 0;
  color: #67808f;
}

.manage-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 20px;
  margin-top: 20px;
}

.panel {
  min-width: 0;
  padding: 20px clamp(14px, 2vw, 24px);
  container-type: inline-size;
}

.panel-head,
.form-actions {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 12px;
}

.panel-head h3 {
  margin: 0;
}

.form-grid {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  gap: 16px;
  margin-top: 18px;
}

.form-grid :deep(.el-form-item) {
  margin-bottom: 0;
}

.form-grid :deep(.el-form-item__content),
.form-grid :deep(.el-input),
.form-grid :deep(.el-select),
.eeg-usage-tip :deep(.el-alert__content) {
  min-width: 0;
}

.form-grid :deep(.el-select) {
  width: 100%;
}

.form-grid :deep(.el-input-number) {
  max-width: 100%;
}

.form-grid :deep(.el-input__wrapper),
.form-grid :deep(.el-select__wrapper) {
  box-sizing: border-box;
  min-height: 36px;
  border-radius: 6px;
}

.eeg-usage-tip {
  margin-top: 12px;
  overflow-wrap: anywhere;
}

.form-actions {
  margin-top: 18px;
  justify-content: flex-end;
}

.count-chip {
  padding: 8px 12px;
  border-radius: 999px;
  background: #eef7f5;
  color: #0f766e;
  font-size: 13px;
}

.table-panel {
  grid-column: 1 / -1;
}

.device-table {
  width: 100%;
  table-layout: fixed;
  border-collapse: collapse;
  font-size: 14px;
  color: var(--el-text-color-regular);
}

.device-table th,
.device-table td {
  padding: 10px 8px;
  text-align: left;
  overflow-wrap: anywhere;
  border-bottom: 1px solid var(--el-border-color-lighter);
}

.device-table th {
  color: var(--el-text-color-secondary);
  font-weight: 500;
}

.device-table tbody tr:nth-child(even) {
  background: var(--el-fill-color-lighter);
}

.eeg-table th:nth-child(3) {
  width: 17%;
}

.device-table th:last-child {
  width: 176px;
}

.camera-preview {
  display: block;
  width: 100%;
  aspect-ratio: 16 / 9;
  max-height: 65vh;
  border: 0;
  background: #111;
}

.camera-table th:nth-child(4) {
  width: 34%;
}

.row-actions {
  display: flex;
  flex-wrap: wrap;
  gap: 4px 12px;
}

.row-actions .el-button,
.form-actions .el-button {
  margin: 0;
  min-height: 36px;
}

.table-empty {
  padding: 18px 0;
  text-align: center;
  color: var(--el-text-color-secondary);
}

/* Use the space left after the navigation rail and panel padding. */
@container (max-width: 1180px) {
  .device-table,
  .device-table tbody {
    display: block;
  }

  .device-table thead {
    display: none;
  }

  .device-table tr {
    display: grid;
    grid-template-columns: minmax(0, 1fr) minmax(0, 1.3fr) minmax(0, 2fr) minmax(0, 1fr) minmax(174px, 1.6fr);
    align-items: start;
    gap: 14px;
    padding: 16px 0;
    border-bottom: 1px solid var(--el-border-color-lighter);
  }

  .device-table td {
    min-width: 0;
    padding: 0;
    border: 0;
  }

  .device-table td[data-label]::before {
    content: attr(data-label);
    display: block;
    margin-bottom: 5px;
    color: var(--el-text-color-secondary);
    font-size: 13px;
  }

  .device-table .actions {
    grid-area: 1 / 5;
    align-self: center;
  }

  .camera-table .endpoint {
    grid-column: 3;
    grid-row: 1;
  }
  .camera-table tr {
    grid-template-columns: minmax(0, 1fr) minmax(0, 1.3fr) minmax(0, 1.7fr) minmax(0, 0.7fr) minmax(0, 1fr) minmax(174px, 1.6fr);
  }
  .camera-table .actions {
    grid-column: 6;
  }
}

@container (max-width: 799px) {
  .device-table tr {
    grid-template-columns: repeat(3, minmax(0, 1fr));
  }

  .device-table .actions,
  .camera-table .endpoint {
    grid-area: auto;
  }

  .device-table .actions {
    grid-column: 1 / -1;
  }

  .camera-table .endpoint {
    grid-column: 1 / -1;
  }
}

@container (max-width: 519px) {
  .device-table tr {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }

  .device-table .endpoint {
    grid-column: 1 / -1;
  }
}

@container (max-width: 335px) {
  .form-grid :deep(.el-form-item) {
    flex-direction: column;
    align-items: stretch;
  }

  .form-grid :deep(.el-form-item__label) {
    justify-content: flex-start;
  }
}

@media (max-width: 1100px) {
  .manage-grid {
    grid-template-columns: minmax(0, 1fr);
  }
}
</style>
