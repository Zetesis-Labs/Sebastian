//! Hand-written `extern` bindings to the ESP-IDF C ABI.
//!
//! We bind the C symbols directly instead of `@cImport`, so Zig never parses the
//! ESP-IDF/newlib headers (translate-c chokes on them for the Xtensa target). The
//! C side is compiled and linked by ESP-IDF; here we only declare the exact
//! layouts and prototypes we call. Struct layouts and enum values are transcribed
//! from the IDF v5.4 headers for esp32s3 (SOC_I2S_HW_VERSION_2). Keep in sync.

pub const esp_err_t = c_int;
pub const ESP_OK: esp_err_t = 0;

// --- Logging -----------------------------------------------------------------
pub const ESP_LOG_ERROR: c_uint = 1;
pub const ESP_LOG_INFO: c_uint = 3;
pub const ESP_LOG_WARN: c_uint = 2;
pub const ESP_LOG_DEBUG: c_uint = 4;
pub extern fn esp_log_write(level: c_uint, tag: [*:0]const u8, format: [*:0]const u8, ...) void;
pub extern fn esp_log_level_set(tag: [*:0]const u8, level: c_uint) void;
pub extern fn esp_err_to_name(code: esp_err_t) [*:0]const u8;

// --- FreeRTOS ----------------------------------------------------------------
pub extern fn vTaskDelay(ticks: u32) void;
pub extern fn vTaskDelete(task: ?*anyopaque) void; // null = delete calling task
pub const TaskFunction_t = ?*const fn (?*anyopaque) callconv(.c) void;
pub const TSK_NO_AFFINITY: c_int = 0x7FFFFFFF;
pub extern fn xTaskCreatePinnedToCore(code: TaskFunction_t, name: [*:0]const u8, stack_depth: u32, params: ?*anyopaque, prio: u32, handle: ?*anyopaque, core_id: c_int) c_int;
// Same, with the stack allocated from a chosen heap (idf_additions.h). Used to
// keep a task's stack OUT of internal RAM: a boot-time internal allocation of a
// few KB splits the contiguous region a LiveKit session needs and the session
// then fails with plenty of free memory (2026-09-22).
pub extern fn xTaskCreatePinnedToCoreWithCaps(code: TaskFunction_t, name: [*:0]const u8, stack_depth: u32, params: ?*anyopaque, prio: u32, handle: ?*anyopaque, core_id: c_int, caps: u32) c_int;
// Minimum free stack the task has ever had, in BYTES: StackType_t is uint8_t
// on the Xtensa port. null = calling task.
pub extern fn uxTaskGetStackHighWaterMark(task: ?*anyopaque) c_uint;

// FreeRTOS queues. xQueueCreate/xQueueSend/xQueueReset are queue.h macros over
// these Generic variants: queue_type 0 = queueQUEUE_TYPE_BASE, copy_position
// 0 = queueSEND_TO_BACK, new_queue 0 = pdFALSE. Returns pdTRUE (1) on success.
pub const QueueHandle_t = ?*anyopaque;
pub extern fn xQueueGenericCreate(queue_length: c_uint, item_size: c_uint, queue_type: u8) QueueHandle_t;
pub extern fn xQueueGenericSend(queue: QueueHandle_t, item: *const anyopaque, ticks_to_wait: u32, copy_position: c_int) c_int;
pub extern fn xQueueReceive(queue: QueueHandle_t, buffer: *anyopaque, ticks_to_wait: u32) c_int;
pub extern fn xQueueGenericReset(queue: QueueHandle_t, new_queue: c_int) c_int;

// --- I2C (esp_driver_i2c / i2c_master) ---------------------------------------
pub const i2c_master_bus_handle_t = ?*anyopaque;
pub const i2c_master_dev_handle_t = ?*anyopaque;

pub const I2C_NUM_0: c_int = 0;
pub const I2C_CLK_SRC_DEFAULT: c_int = 11; // SOC_MOD_CLK_XTAL (esp32s3)
pub const I2C_ADDR_BIT_LEN_7: c_int = 0;

pub const i2c_master_bus_config_t = extern struct {
    i2c_port: c_int,
    sda_io_num: c_int,
    scl_io_num: c_int,
    clk_source: c_int,
    glitch_ignore_cnt: u8,
    intr_priority: c_int,
    trans_queue_depth: usize,
    flags: packed struct(u32) {
        enable_internal_pullup: u1 = 0,
        allow_pd: u1 = 0,
        _pad: u30 = 0,
    },
};

pub const i2c_device_config_t = extern struct {
    dev_addr_length: c_int,
    device_address: u16,
    scl_speed_hz: u32,
    scl_wait_us: u32,
    flags: packed struct(u32) {
        disable_ack_check: u1 = 0,
        _pad: u31 = 0,
    },
};

pub extern fn i2c_new_master_bus(cfg: *const i2c_master_bus_config_t, ret: *i2c_master_bus_handle_t) esp_err_t;
pub extern fn i2c_master_bus_add_device(bus: i2c_master_bus_handle_t, cfg: *const i2c_device_config_t, ret: *i2c_master_dev_handle_t) esp_err_t;
pub extern fn i2c_master_transmit(dev: i2c_master_dev_handle_t, buf: [*]const u8, size: usize, timeout_ms: c_int) esp_err_t;
pub extern fn i2c_master_receive(dev: i2c_master_dev_handle_t, buf: [*]u8, size: usize, timeout_ms: c_int) esp_err_t;
pub extern fn i2c_master_probe(bus: i2c_master_bus_handle_t, address: u16, timeout_ms: c_int) esp_err_t;

// --- I2S (esp_driver_i2s / i2s_std) ------------------------------------------
pub const i2s_chan_handle_t = ?*anyopaque;

pub const I2S_NUM_0: c_int = 0;
pub const I2S_NUM_1: c_int = 1;
pub const I2S_ROLE_MASTER: c_int = 0;
pub const I2S_ROLE_SLAVE: c_int = 1;
pub const I2S_DATA_BIT_WIDTH_32BIT: c_int = 32;
pub const I2S_SLOT_MODE_STEREO: c_int = 2;
pub const I2S_SLOT_BIT_WIDTH_AUTO: c_int = 0;
pub const I2S_MCLK_MULTIPLE_256: c_int = 256;
pub const I2S_STD_SLOT_BOTH: c_int = 3; // BIT(0) | BIT(1)
pub const I2S_CLK_SRC_DEFAULT: c_int = 6; // SOC_MOD_CLK_PLL_F160M (esp32s3)
pub const I2S_GPIO_UNUSED: c_int = -1;

pub const i2s_chan_config_t = extern struct {
    id: c_int,
    role: c_int,
    dma_desc_num: u32,
    dma_frame_num: u32,
    auto_clear_after_cb: bool,
    auto_clear_before_cb: bool,
    allow_pd: bool,
    intr_priority: c_int,
};

pub const i2s_std_clk_config_t = extern struct {
    sample_rate_hz: u32,
    clk_src: c_int,
    ext_clk_freq_hz: u32,
    mclk_multiple: c_int,
};

pub const i2s_std_slot_config_t = extern struct {
    data_bit_width: c_int,
    slot_bit_width: c_int,
    slot_mode: c_int,
    slot_mask: c_int,
    ws_width: u32,
    ws_pol: bool,
    bit_shift: bool,
    left_align: bool,
    big_endian: bool,
    bit_order_lsb: bool,
};

pub const i2s_std_gpio_config_t = extern struct {
    mclk: c_int,
    bclk: c_int,
    ws: c_int,
    dout: c_int,
    din: c_int,
    invert_flags: packed struct(u32) {
        mclk_inv: u1 = 0,
        bclk_inv: u1 = 0,
        ws_inv: u1 = 0,
        _pad: u29 = 0,
    },
};

pub const i2s_std_config_t = extern struct {
    clk_cfg: i2s_std_clk_config_t,
    slot_cfg: i2s_std_slot_config_t,
    gpio_cfg: i2s_std_gpio_config_t,
};

pub extern fn i2s_new_channel(cfg: *const i2s_chan_config_t, tx: ?*i2s_chan_handle_t, rx: ?*i2s_chan_handle_t) esp_err_t;
pub extern fn i2s_channel_init_std_mode(handle: i2s_chan_handle_t, cfg: *const i2s_std_config_t) esp_err_t;
pub extern fn i2s_channel_enable(handle: i2s_chan_handle_t) esp_err_t;
pub extern fn i2s_channel_read(handle: i2s_chan_handle_t, dest: *anyopaque, size: usize, bytes_read: *usize, timeout_ms: u32) esp_err_t;
pub extern fn i2s_channel_write(handle: i2s_chan_handle_t, src: *const anyopaque, size: usize, bytes_written: *usize, timeout_ms: u32) esp_err_t;
pub extern fn i2s_channel_disable(handle: i2s_chan_handle_t) esp_err_t;
pub extern fn abort() noreturn;

// =============================================================================
// Milestone 2 — LiveKit audio (render path: agent voice → speaker)
// =============================================================================

// --- esp_codec_dev -----------------------------------------------------------
pub const esp_codec_dev_handle_t = ?*anyopaque;
pub const audio_codec_data_if_t = anyopaque;

pub const ESP_CODEC_DEV_TYPE_IN: c_int = 1;
pub const ESP_CODEC_DEV_TYPE_OUT: c_int = 2;
pub const ESP_CODEC_DEV_OK: c_int = 0;

pub const esp_codec_dev_sample_info_t = extern struct {
    bits_per_sample: u8,
    channel: u8,
    channel_mask: u16,
    sample_rate: u32,
    mclk_multiple: c_int,
};

pub const audio_codec_if_t = extern struct {
    open: ?*const fn (*const audio_codec_if_t, ?*anyopaque, c_int) callconv(.c) c_int = null,
    is_open: ?*const fn (*const audio_codec_if_t) callconv(.c) bool = null,
    enable: ?*const fn (*const audio_codec_if_t, bool) callconv(.c) c_int = null,
    set_fs: ?*const fn (*const audio_codec_if_t, *esp_codec_dev_sample_info_t) callconv(.c) c_int = null,
    mute: ?*const fn (*const audio_codec_if_t, bool) callconv(.c) c_int = null,
    set_vol: ?*const fn (*const audio_codec_if_t, f32) callconv(.c) c_int = null,
    set_mic_gain: ?*const fn (*const audio_codec_if_t, f32) callconv(.c) c_int = null,
    set_mic_channel_gain: ?*const fn (*const audio_codec_if_t, u16, f32) callconv(.c) c_int = null,
    mute_mic: ?*const fn (*const audio_codec_if_t, bool) callconv(.c) c_int = null,
    set_reg: ?*const fn (*const audio_codec_if_t, c_int, c_int) callconv(.c) c_int = null,
    get_reg: ?*const fn (*const audio_codec_if_t, c_int, *c_int) callconv(.c) c_int = null,
    dump_reg: ?*const fn (*const audio_codec_if_t) callconv(.c) void = null,
    close: ?*const fn (*const audio_codec_if_t) callconv(.c) c_int = null,
};

pub const audio_codec_i2s_cfg_t = extern struct {
    port: u8,
    rx_handle: ?*anyopaque = null,
    tx_handle: ?*anyopaque = null,
};

pub const esp_codec_dev_cfg_t = extern struct {
    dev_type: c_int,
    codec_if: ?*const audio_codec_if_t,
    data_if: ?*const audio_codec_data_if_t,
};

pub extern fn audio_codec_new_i2s_data(cfg: *audio_codec_i2s_cfg_t) ?*const audio_codec_data_if_t;
pub extern fn esp_codec_dev_new(cfg: *esp_codec_dev_cfg_t) esp_codec_dev_handle_t;
pub extern fn esp_codec_dev_set_out_vol(dev: esp_codec_dev_handle_t, volume: c_int) c_int;

// --- av_render / esp_capture -------------------------------------------------
pub const audio_render_handle_t = ?*anyopaque;
pub const av_render_handle_t = ?*anyopaque;
pub const esp_capture_handle_t = ?*anyopaque;

pub const i2s_render_cfg_t = extern struct {
    play_handle: esp_codec_dev_handle_t,
    cb: ?*const anyopaque = null,
    fixed_clock: bool = false,
    ctx: ?*anyopaque = null,
};

pub const av_render_cfg_t = extern struct {
    audio_render: audio_render_handle_t,
    video_render: ?*anyopaque = null,
    sync_mode: c_int = 0,
    audio_raw_fifo_size: u32 = 0,
    video_raw_fifo_size: u32 = 0,
    audio_render_fifo_size: u32 = 0,
    video_render_fifo_size: u32 = 0,
    quit_when_eos: bool = false,
    allow_drop_data: bool = false,
    pause_render_only: bool = false,
    pause_on_first_frame: bool = false,
    ctx: ?*anyopaque = null,
    video_cvt_in_render: bool = false,
};

pub const av_render_audio_frame_info_t = extern struct {
    channel: u8,
    bits_per_sample: u8,
    sample_rate: u32,
};

pub extern fn av_render_alloc_i2s_render(cfg: *i2s_render_cfg_t) audio_render_handle_t;
pub extern fn av_render_open(cfg: *av_render_cfg_t) av_render_handle_t;
pub extern fn av_render_set_fixed_frame_info(render: av_render_handle_t, info: *av_render_audio_frame_info_t) c_int;
pub extern fn av_render_flush(render: av_render_handle_t) c_int;
pub extern fn av_render_reset(render: av_render_handle_t) c_int;

pub const av_render_fifo_cfg_t = extern struct {
    raw_fifo_size: u32,
    render_fifo_size: u32,
};
pub extern fn av_render_config_audio_fifo(render: av_render_handle_t, cfg: *av_render_fifo_cfg_t) c_int;
pub extern fn av_render_set_audio_threshold(render: av_render_handle_t, threshold: u32) c_int;
pub extern fn esp_audio_dec_register_default() c_int;
pub extern fn esp_audio_enc_register_default() c_int;

// --- LiveKit room ------------------------------------------------------------
pub const livekit_room_handle_t = ?*anyopaque;
pub const livekit_data_stream_handle_t = ?*anyopaque;
pub const LIVEKIT_ERR_NONE: c_int = 0;
pub const LIVEKIT_MEDIA_TYPE_NONE: c_int = 0;
pub const LIVEKIT_MEDIA_TYPE_AUDIO: c_int = 1;
pub const LIVEKIT_AUDIO_CODEC_OPUS: c_int = 3;

pub const livekit_video_encode_options_t = extern struct {
    codec: c_int,
    width: c_int,
    height: c_int,
    fps: c_int,
};
pub const livekit_audio_encode_options_t = extern struct {
    codec: c_int,
    sample_rate: u32,
    channel_count: u8,
};
pub const livekit_pub_options_t = extern struct {
    kind: c_int,
    video_encode: livekit_video_encode_options_t,
    audio_encode: livekit_audio_encode_options_t,
    capturer: esp_capture_handle_t,
};
pub const livekit_sub_options_t = extern struct {
    kind: c_int,
    renderer: av_render_handle_t,
};
pub const livekit_participant_info_t = extern struct {
    sid: ?[*:0]const u8,
    identity: ?[*:0]const u8,
    name: ?[*:0]const u8,
    metadata: ?[*:0]const u8,
    kind: c_int,
    state: c_int,
};
pub const livekit_data_stream_options_t = extern struct {
    topic: [*:0]const u8,
    is_text: bool = false,
    total_length: u64 = 0,
    has_total_length: bool = false,
};
pub const livekit_data_payload_t = extern struct {
    bytes: ?[*]u8,
    size: usize,
};
pub const livekit_data_received_t = extern struct {
    payload: livekit_data_payload_t,
    topic: ?[*:0]u8,
    sender_identity: ?[*:0]u8,
};
pub const livekit_room_options_t = extern struct {
    publish: livekit_pub_options_t,
    subscribe: livekit_sub_options_t,
    on_state_changed: ?*const fn (c_int, ?*anyopaque) callconv(.c) void = null,
    on_rpc_result: ?*const anyopaque = null,
    on_data_received: ?*const fn (*const livekit_data_received_t, ?*anyopaque) callconv(.c) void = null,
    on_room_info: ?*const anyopaque = null,
    on_participant_info: ?*const fn (*const livekit_participant_info_t, ?*anyopaque) callconv(.c) void = null,
    ctx: ?*anyopaque = null,
};

pub const livekit_data_publish_options_t = extern struct {
    payload: *livekit_data_payload_t,
    topic: [*:0]const u8,
    lossy: bool = false,
    destination_identities: ?[*][*:0]const u8 = null,
    destination_identities_count: c_int = 0,
};
pub extern fn livekit_room_publish_data(handle: livekit_room_handle_t, options: *const livekit_data_publish_options_t) c_int;

pub extern fn livekit_system_init() c_int;
pub extern fn livekit_room_create(handle: *livekit_room_handle_t, options: *const livekit_room_options_t) c_int;
pub extern fn livekit_room_connect(handle: livekit_room_handle_t, server_url: [*:0]const u8, token: [*:0]const u8) c_int;
pub extern fn livekit_room_close(handle: livekit_room_handle_t) c_int;
pub extern fn livekit_room_destroy(handle: livekit_room_handle_t) c_int;
pub extern fn livekit_room_get_state(handle: livekit_room_handle_t) c_int;
pub extern fn livekit_connection_state_str(state: c_int) [*:0]const u8;
pub extern fn livekit_room_data_stream_open(handle: livekit_room_handle_t, options: *const livekit_data_stream_options_t, stream: *livekit_data_stream_handle_t) c_int;
pub extern fn livekit_room_data_stream_write(handle: livekit_room_handle_t, stream: livekit_data_stream_handle_t, data: [*]const u8, size: usize) c_int;
pub extern fn livekit_room_data_stream_close(handle: livekit_room_handle_t, stream: livekit_data_stream_handle_t) c_int;
pub const LIVEKIT_CONNECTION_STATE_DISCONNECTED: c_int = 0;
pub const LIVEKIT_CONNECTION_STATE_CONNECTED: c_int = 2;
pub const LIVEKIT_CONNECTION_STATE_FAILED: c_int = 4;
pub const LIVEKIT_PARTICIPANT_KIND_AGENT: c_int = 4;
pub const LIVEKIT_PARTICIPANT_STATE_ACTIVE: c_int = 2;

// --- heap capabilities -------------------------------------------------------
pub const MALLOC_CAP_DMA: u32 = 1 << 3;
pub const MALLOC_CAP_8BIT: u32 = 1 << 2;
pub const MALLOC_CAP_SPIRAM: u32 = 1 << 10;
pub const MALLOC_CAP_INTERNAL: u32 = 1 << 11;
pub extern fn heap_caps_malloc(size: usize, caps: u32) ?*anyopaque;
pub extern fn heap_caps_get_free_size(caps: u32) usize;
pub extern fn heap_caps_get_largest_free_block(caps: u32) usize;
/// Walks every heap and validates block headers (poisoning canaries when
/// enabled). print_errors=true logs each corrupted block's address.
pub extern fn heap_caps_check_integrity_all(print_errors: bool) bool;

// --- WiFi (example_utils) + SNTP ---------------------------------------------
pub extern fn lk_example_network_connect() bool;
// NVS-backed WiFi + serial provisioning (main/provisioning.c). net_connect uses
// provisioned creds, falling back to the compiled default.
pub extern fn sebastian_net_connect() bool;
pub extern fn sebastian_provisioning_start() void;
/// True while a `sebastian.config.get` keeps the USB-serial window open (120 s).
pub extern fn sebastian_provisioning_hold() bool;

// Fleet provisioning + adoption (main/sebastian_fleet.h).
pub extern fn sebastian_provisioning_apply(json: [*:0]const u8, err: [*]u8, err_size: usize) bool;
pub extern fn sebastian_get_device_secret(out: [*]u8, size: usize) bool;
pub extern fn sebastian_get_org_secret(out: [*]u8, size: usize) bool;
pub extern fn sebastian_enroll(base_url: [*:0]const u8, device_id: [*:0]const u8, org_secret: [*:0]const u8, device_secret: [*:0]const u8) c_int;
pub extern fn sebastian_ensure_device_secret() bool;
pub extern fn sebastian_report_running_config(base_url: [*:0]const u8, device_id: [*:0]const u8, secret: [*:0]const u8) c_int;
pub extern fn sebastian_mark_bound() void;
pub extern fn sebastian_clear_bound() void;
pub extern fn sebastian_is_bound() bool;
pub extern fn sebastian_get_cfg_version(out: [*]u8, size: usize) bool;
pub extern fn sebastian_session_create(base_url: [*:0]const u8, device_id: [*:0]const u8, secret: [*:0]const u8, json_body: ?[*:0]const u8, clip1: ?[*]const i16, clip1_len: usize, clip2: ?[*]const i16, clip2_len: usize, url_out: [*]u8, url_size: usize, token_out: [*]u8, token_size: usize, listen_out: ?*bool) c_int;
pub extern fn sebastian_request_meeting(base_url: [*:0]const u8, device_id: [*:0]const u8, secret: [*:0]const u8, id_out: [*]u8, id_size: usize) c_int;
pub extern fn sebastian_report_meeting(base_url: [*:0]const u8, device_id: [*:0]const u8, secret: [*:0]const u8, meeting_id: [*:0]const u8, state: [*:0]const u8, reason: [*:0]const u8) c_int;
pub extern fn sebastian_http_get_auth(url: [*:0]const u8, device_id: ?[*:0]const u8, secret: ?[*:0]const u8, capture_header: ?[*:0]const u8, hdr_out: ?[*]u8, hdr_size: usize, out: [*]u8, out_size: usize, status: ?*c_int) c_int;
pub extern fn sebastian_http_get_auth2(url: [*:0]const u8, device_id: ?[*:0]const u8, secret: ?[*:0]const u8, header1: ?[*:0]const u8, hdr1_out: ?[*]u8, hdr1_size: usize, header2: ?[*:0]const u8, hdr2_out: ?[*]u8, hdr2_size: usize, out: [*]u8, out_size: usize, status: ?*c_int) c_int;
pub extern fn sebastian_http_get_auth3(url: [*:0]const u8, device_id: ?[*:0]const u8, secret: ?[*:0]const u8, header1: ?[*:0]const u8, hdr1_out: ?[*]u8, hdr1_size: usize, header2: ?[*:0]const u8, hdr2_out: ?[*]u8, hdr2_size: usize, header3: ?[*:0]const u8, hdr3_out: ?[*]u8, hdr3_size: usize, out: [*]u8, out_size: usize, status: ?*c_int) c_int;
pub extern fn sebastian_http_get_auth4(url: [*:0]const u8, device_id: ?[*:0]const u8, secret: ?[*:0]const u8, header1: ?[*:0]const u8, hdr1_out: ?[*]u8, hdr1_size: usize, header2: ?[*:0]const u8, hdr2_out: ?[*]u8, hdr2_size: usize, header3: ?[*:0]const u8, hdr3_out: ?[*]u8, hdr3_size: usize, header4: ?[*:0]const u8, hdr4_out: ?[*]u8, hdr4_size: usize, out: [*]u8, out_size: usize, status: ?*c_int) c_int;
pub extern fn sebastian_meeting_push(cmd: [*:0]const u8, id: [*:0]const u8, origin: u8) void;
pub extern fn sebastian_meeting_take(cmd: [*]u8, cmd_size: usize, id: [*]u8, id_size: usize, origin: ?*u8) bool;
pub extern fn sebastian_announcement_push(id: [*:0]const u8) void;
pub extern fn sebastian_announcement_take(id: [*]u8, id_size: usize) bool;
pub extern fn sebastian_announcement_forget(id: [*:0]const u8) void;
pub extern fn sebastian_meeting_set_active(active: bool) void;
pub extern fn sebastian_playback_push(verb: [*:0]const u8, id: [*:0]const u8) void;
pub extern fn sebastian_playback_take(verb: [*]u8, verb_size: usize, id: [*]u8, id_size: usize) bool;
pub extern fn sebastian_meeting_is_active() bool;
pub extern fn sebastian_meeting_set_recordable(recordable: bool) void;
pub extern fn sebastian_meeting_is_recordable() bool;
pub extern fn sebastian_announce_start(id: [*:0]const u8, prof: [*:0]const u8, cr: [*:0]const u8) void;
pub extern fn sebastian_announce_set(key: [*:0]const u8, value: [*:0]const u8) void;
pub extern fn sebastian_announce_event(event: [*:0]const u8) void;
pub extern fn sebastian_announce_last_event() [*:0]const u8;
pub extern fn sebastian_adopt_accepted() bool;
pub extern fn sebastian_adopt_start() void;
pub extern fn sebastian_adopt_session_active(active: bool) void;
pub extern fn sebastian_adopt_consent_pending() bool;
pub extern fn sebastian_adopt_consent_grant() void;
// Mirror ESP_LOG to a remote UDP syslog server (config in NVS). Call after the
// network is up; no-op if syslog_ip is unprovisioned. See syslog_sink.c.
pub extern fn sebastian_syslog_start() void;
pub extern fn sebastian_get_token_url(out: [*]u8, out_size: usize) bool;
pub extern fn esp_sntp_setoperatingmode(mode: u8) void;
pub extern fn esp_sntp_setservername(idx: u8, server: [*:0]const u8) void;
pub extern fn esp_sntp_init() void;

// --- esp_capture (mic path: your voice → agent) ------------------------------
pub const esp_capture_audio_src_if_t = anyopaque;
pub const ESP_CAPTURE_SYNC_MODE_AUDIO: c_int = 2;

pub const esp_capture_audio_aec_src_cfg_t = extern struct {
    mic_layout: ?[*:0]const u8 = null,
    record_handle: ?*anyopaque = null,
    channel: u8 = 0,
    channel_mask: u8 = 0,
    data_on_vad: bool = false,
};

pub const esp_capture_cfg_t = extern struct {
    sync_mode: c_int = 0,
    audio_src: ?*esp_capture_audio_src_if_t = null,
    video_src: ?*anyopaque = null,
};

pub extern fn esp_capture_new_audio_aec_src(cfg: *esp_capture_audio_aec_src_cfg_t) ?*esp_capture_audio_src_if_t;
pub extern fn esp_capture_open(cfg: *esp_capture_cfg_t, capture: *esp_capture_handle_t) c_int;

// Plain device source (no on-chip AEC; the XVF3800 already does AEC in hardware).
pub const esp_capture_audio_dev_src_cfg_t = extern struct {
    record_handle: esp_codec_dev_handle_t,
};
pub extern fn esp_capture_new_audio_dev_src(cfg: *esp_capture_audio_dev_src_cfg_t) ?*esp_capture_audio_src_if_t;

// --- WiFi power save (off, for real-time audio stability) --------------------
pub const WIFI_PS_NONE: c_int = 0;
// usb_mic mode: audio rides USB, WiFi is telemetry/control only — modem sleep on.
pub const WIFI_PS_MIN_MODEM: c_int = 1;
pub extern fn esp_wifi_set_ps(ps_type: c_int) esp_err_t;

// --- Device identity (control-plane device id) --------------------------------
pub const ESP_MAC_WIFI_STA: c_int = 0;
pub extern fn esp_read_mac(mac: [*]u8, mac_type: c_int) esp_err_t;

// --- mic diagnostics (per-channel peak) ---
pub extern fn esp_codec_dev_open(dev: esp_codec_dev_handle_t, fs: *esp_codec_dev_sample_info_t) c_int;
pub extern fn esp_codec_dev_read(dev: esp_codec_dev_handle_t, data: *anyopaque, len: c_int) c_int;
pub extern fn esp_codec_dev_close(dev: esp_codec_dev_handle_t) c_int;
pub extern fn esp_timer_get_time() i64;
pub extern fn esp_restart() noreturn;
// esp_reset_reason_t (esp_system.h): the cause of the last reset. Logged over
// syslog at boot because the ROM's own `rst:0x..` line and any panic backtrace
// only reach the UART/USB-JTAG console, which nothing reads in the field.
pub extern fn esp_reset_reason() c_int;
// Logs (and erases) the core dump left in flash by a previous panic. See
// main/coredump_report.c.
pub extern fn sebastian_coredump_report() void;
pub extern fn sebastian_heap_diag_start() void;
pub extern fn sebastian_cpu_report(label: [*:0]const u8) void;
pub extern fn sebastian_playback_diag(render_peak: u32, render: ?*anyopaque) void;
pub extern fn sebastian_heap_log(label: [*:0]const u8) void;
pub extern fn sebastian_heap_trace_begin() void;
pub extern fn sebastian_heap_trace_end() void;

pub const I2S_DATA_BIT_WIDTH_16BIT: c_int = 16;
pub const I2S_SLOT_BIT_WIDTH_32BIT: c_int = 32;

// --- custom esp_capture audio source (mic_src.zig) ---------------------------
// dev_src opens the codec in mono without a channel_mask, so the I2S mono read
// lands on the LEFT slot (silence). The XVF3800 puts the processed voice on the
// RIGHT slot, so we need a source that opens with channel_mask = RIGHT.
pub const ESP_CAPTURE_ERR_OK: c_int = 0;
pub const ESP_CAPTURE_ERR_NOT_SUPPORTED: c_int = -3;
pub const ESP_CAPTURE_ERR_INTERNAL: c_int = -8;
pub const ESP_CAPTURE_FMT_ID_PCM: c_uint = 0x204D4350; // 4CC 'P','C','M',' '
pub const I2S_STD_SLOT_RIGHT: u16 = 2; // BIT(1)

pub const esp_capture_audio_info_t = extern struct {
    format_id: c_uint = 0,
    sample_rate: u32 = 0,
    channel: u8 = 0,
    bits_per_sample: u8 = 0,
};

pub const esp_capture_stream_frame_t = extern struct {
    stream_type: c_uint = 0,
    pts: u32 = 0,
    data: [*c]u8 = null,
    size: c_int = 0,
};

pub const esp_capture_audio_src_iface_t = extern struct {
    open: ?*const fn (*esp_capture_audio_src_iface_t) callconv(.c) c_int = null,
    get_support_codecs: ?*const fn (*esp_capture_audio_src_iface_t, *[*c]const c_uint, *u8) callconv(.c) c_int = null,
    set_fixed_caps: ?*const fn (*esp_capture_audio_src_iface_t, *const esp_capture_audio_info_t) callconv(.c) c_int = null,
    negotiate_caps: ?*const fn (*esp_capture_audio_src_iface_t, *esp_capture_audio_info_t, *esp_capture_audio_info_t) callconv(.c) c_int = null,
    start: ?*const fn (*esp_capture_audio_src_iface_t) callconv(.c) c_int = null,
    read_frame: ?*const fn (*esp_capture_audio_src_iface_t, *esp_capture_stream_frame_t) callconv(.c) c_int = null,
    stop: ?*const fn (*esp_capture_audio_src_iface_t) callconv(.c) c_int = null,
    close: ?*const fn (*esp_capture_audio_src_iface_t) callconv(.c) c_int = null,
};

// --- USB Audio Class device (espressif__usb_device_uac, USB-mic mode) --------
// input_cb runs on the component's usb_mic_task and may block on I2S: the
// task's vTaskDelayUntil pacing absorbs the wait, so the capture stays
// consumer-paced exactly like mic_src under esp_capture.
pub const uac_input_cb_t = ?*const fn ([*]u8, usize, *usize, ?*anyopaque) callconv(.c) esp_err_t;
pub const uac_output_cb_t = ?*const fn ([*]u8, usize, ?*anyopaque) callconv(.c) esp_err_t;
pub const uac_set_mute_cb_t = ?*const fn (u32, ?*anyopaque) callconv(.c) void;
pub const uac_set_volume_cb_t = ?*const fn (u32, ?*anyopaque) callconv(.c) void;

// Layout assumes CONFIG_USB_DEVICE_UAC_AS_PART=n (two extra c_int fields when
// set — abi_check.c would catch the drift).
pub const uac_device_config_t = extern struct {
    skip_tinyusb_init: bool = false,
    output_cb: uac_output_cb_t = null,
    input_cb: uac_input_cb_t = null,
    set_mute_cb: uac_set_mute_cb_t = null,
    set_volume_cb: uac_set_volume_cb_t = null,
    cb_ctx: ?*anyopaque = null,
};

pub extern fn uac_device_init(config: *uac_device_config_t) esp_err_t;

// =============================================================================
// ABI layout guards
// =============================================================================

const std = @import("std");

// The layouts above are transcribed by hand from C headers: an IDF or
// LiveKit/esp_capture/esp_codec_dev/av_render upgrade that changes a field,
// its order or its alignment breaks them SILENTLY at runtime. This block is
// the Zig half of the contract; main/abi_check.c is the C half, checking the
// same literals against the real headers. A failed assert here means the Zig
// declaration drifted; a failed _Static_assert there means the headers did.
// Keep both in sync.
//
// Layouts assume the ESP32-S3 ILP32 ABI (pointers/usize 4 bytes, enums 4,
// u64 8-aligned). Host builds never import this file, so nothing here is
// evaluated off-target. Literals verified against IDF v5.4 and the vendored
// components in managed_components/ (2026-07).
comptime {
    // --- IDF esp_driver_i2c ---
    std.debug.assert(@sizeOf(i2c_master_bus_config_t) == 32);
    std.debug.assert(@offsetOf(i2c_master_bus_config_t, "i2c_port") == 0);
    std.debug.assert(@offsetOf(i2c_master_bus_config_t, "sda_io_num") == 4);
    std.debug.assert(@offsetOf(i2c_master_bus_config_t, "scl_io_num") == 8);
    std.debug.assert(@offsetOf(i2c_master_bus_config_t, "clk_source") == 12);
    std.debug.assert(@offsetOf(i2c_master_bus_config_t, "glitch_ignore_cnt") == 16);
    std.debug.assert(@offsetOf(i2c_master_bus_config_t, "intr_priority") == 20);
    std.debug.assert(@offsetOf(i2c_master_bus_config_t, "trans_queue_depth") == 24);
    std.debug.assert(@offsetOf(i2c_master_bus_config_t, "flags") == 28);
    std.debug.assert(@sizeOf(i2c_device_config_t) == 20);
    std.debug.assert(@offsetOf(i2c_device_config_t, "dev_addr_length") == 0);
    std.debug.assert(@offsetOf(i2c_device_config_t, "device_address") == 4);
    std.debug.assert(@offsetOf(i2c_device_config_t, "scl_speed_hz") == 8);
    std.debug.assert(@offsetOf(i2c_device_config_t, "scl_wait_us") == 12);
    std.debug.assert(@offsetOf(i2c_device_config_t, "flags") == 16);

    // --- IDF esp_driver_i2s ---
    std.debug.assert(@sizeOf(i2s_chan_config_t) == 24);
    std.debug.assert(@offsetOf(i2s_chan_config_t, "id") == 0);
    std.debug.assert(@offsetOf(i2s_chan_config_t, "role") == 4);
    std.debug.assert(@offsetOf(i2s_chan_config_t, "dma_desc_num") == 8);
    std.debug.assert(@offsetOf(i2s_chan_config_t, "dma_frame_num") == 12);
    std.debug.assert(@offsetOf(i2s_chan_config_t, "auto_clear_after_cb") == 16);
    std.debug.assert(@offsetOf(i2s_chan_config_t, "auto_clear_before_cb") == 17);
    std.debug.assert(@offsetOf(i2s_chan_config_t, "allow_pd") == 18);
    std.debug.assert(@offsetOf(i2s_chan_config_t, "intr_priority") == 20);
    std.debug.assert(@sizeOf(i2s_std_clk_config_t) == 16);
    std.debug.assert(@offsetOf(i2s_std_clk_config_t, "sample_rate_hz") == 0);
    std.debug.assert(@offsetOf(i2s_std_clk_config_t, "clk_src") == 4);
    std.debug.assert(@offsetOf(i2s_std_clk_config_t, "ext_clk_freq_hz") == 8);
    std.debug.assert(@offsetOf(i2s_std_clk_config_t, "mclk_multiple") == 12);
    std.debug.assert(@sizeOf(i2s_std_slot_config_t) == 28);
    std.debug.assert(@offsetOf(i2s_std_slot_config_t, "data_bit_width") == 0);
    std.debug.assert(@offsetOf(i2s_std_slot_config_t, "slot_bit_width") == 4);
    std.debug.assert(@offsetOf(i2s_std_slot_config_t, "slot_mode") == 8);
    std.debug.assert(@offsetOf(i2s_std_slot_config_t, "slot_mask") == 12);
    std.debug.assert(@offsetOf(i2s_std_slot_config_t, "ws_width") == 16);
    std.debug.assert(@offsetOf(i2s_std_slot_config_t, "ws_pol") == 20);
    std.debug.assert(@offsetOf(i2s_std_slot_config_t, "bit_shift") == 21);
    std.debug.assert(@offsetOf(i2s_std_slot_config_t, "left_align") == 22);
    std.debug.assert(@offsetOf(i2s_std_slot_config_t, "big_endian") == 23);
    std.debug.assert(@offsetOf(i2s_std_slot_config_t, "bit_order_lsb") == 24);
    std.debug.assert(@sizeOf(i2s_std_gpio_config_t) == 24);
    std.debug.assert(@offsetOf(i2s_std_gpio_config_t, "mclk") == 0);
    std.debug.assert(@offsetOf(i2s_std_gpio_config_t, "bclk") == 4);
    std.debug.assert(@offsetOf(i2s_std_gpio_config_t, "ws") == 8);
    std.debug.assert(@offsetOf(i2s_std_gpio_config_t, "dout") == 12);
    std.debug.assert(@offsetOf(i2s_std_gpio_config_t, "din") == 16);
    std.debug.assert(@offsetOf(i2s_std_gpio_config_t, "invert_flags") == 20);
    std.debug.assert(@sizeOf(i2s_std_config_t) == 68);
    std.debug.assert(@offsetOf(i2s_std_config_t, "clk_cfg") == 0);
    std.debug.assert(@offsetOf(i2s_std_config_t, "slot_cfg") == 16);
    std.debug.assert(@offsetOf(i2s_std_config_t, "gpio_cfg") == 44);

    // --- esp_codec_dev ---
    std.debug.assert(@sizeOf(esp_codec_dev_sample_info_t) == 12);
    std.debug.assert(@offsetOf(esp_codec_dev_sample_info_t, "bits_per_sample") == 0);
    std.debug.assert(@offsetOf(esp_codec_dev_sample_info_t, "channel") == 1);
    std.debug.assert(@offsetOf(esp_codec_dev_sample_info_t, "channel_mask") == 2);
    std.debug.assert(@offsetOf(esp_codec_dev_sample_info_t, "sample_rate") == 4);
    std.debug.assert(@offsetOf(esp_codec_dev_sample_info_t, "mclk_multiple") == 8);
    std.debug.assert(@sizeOf(audio_codec_if_t) == 52);
    std.debug.assert(@offsetOf(audio_codec_if_t, "open") == 0);
    std.debug.assert(@offsetOf(audio_codec_if_t, "close") == 48);
    std.debug.assert(@sizeOf(audio_codec_i2s_cfg_t) == 12);
    std.debug.assert(@offsetOf(audio_codec_i2s_cfg_t, "port") == 0);
    std.debug.assert(@offsetOf(audio_codec_i2s_cfg_t, "rx_handle") == 4);
    std.debug.assert(@offsetOf(audio_codec_i2s_cfg_t, "tx_handle") == 8);
    std.debug.assert(@sizeOf(esp_codec_dev_cfg_t) == 12);
    std.debug.assert(@offsetOf(esp_codec_dev_cfg_t, "dev_type") == 0);
    std.debug.assert(@offsetOf(esp_codec_dev_cfg_t, "codec_if") == 4);
    std.debug.assert(@offsetOf(esp_codec_dev_cfg_t, "data_if") == 8);

    // --- av_render ---
    std.debug.assert(@sizeOf(i2s_render_cfg_t) == 16);
    std.debug.assert(@offsetOf(i2s_render_cfg_t, "play_handle") == 0);
    std.debug.assert(@offsetOf(i2s_render_cfg_t, "cb") == 4);
    std.debug.assert(@offsetOf(i2s_render_cfg_t, "fixed_clock") == 8);
    std.debug.assert(@offsetOf(i2s_render_cfg_t, "ctx") == 12);
    std.debug.assert(@sizeOf(av_render_cfg_t) == 40);
    std.debug.assert(@offsetOf(av_render_cfg_t, "audio_render") == 0);
    std.debug.assert(@offsetOf(av_render_cfg_t, "video_render") == 4);
    std.debug.assert(@offsetOf(av_render_cfg_t, "sync_mode") == 8);
    std.debug.assert(@offsetOf(av_render_cfg_t, "audio_raw_fifo_size") == 12);
    std.debug.assert(@offsetOf(av_render_cfg_t, "video_raw_fifo_size") == 16);
    std.debug.assert(@offsetOf(av_render_cfg_t, "audio_render_fifo_size") == 20);
    std.debug.assert(@offsetOf(av_render_cfg_t, "video_render_fifo_size") == 24);
    std.debug.assert(@offsetOf(av_render_cfg_t, "quit_when_eos") == 28);
    std.debug.assert(@offsetOf(av_render_cfg_t, "allow_drop_data") == 29);
    std.debug.assert(@offsetOf(av_render_cfg_t, "pause_render_only") == 30);
    std.debug.assert(@offsetOf(av_render_cfg_t, "pause_on_first_frame") == 31);
    std.debug.assert(@offsetOf(av_render_cfg_t, "ctx") == 32);
    std.debug.assert(@offsetOf(av_render_cfg_t, "video_cvt_in_render") == 36);
    std.debug.assert(@sizeOf(av_render_audio_frame_info_t) == 8);
    std.debug.assert(@offsetOf(av_render_audio_frame_info_t, "channel") == 0);
    std.debug.assert(@offsetOf(av_render_audio_frame_info_t, "bits_per_sample") == 1);
    std.debug.assert(@offsetOf(av_render_audio_frame_info_t, "sample_rate") == 4);

    // --- LiveKit SDK ---
    std.debug.assert(@sizeOf(livekit_video_encode_options_t) == 16);
    std.debug.assert(@offsetOf(livekit_video_encode_options_t, "codec") == 0);
    std.debug.assert(@offsetOf(livekit_video_encode_options_t, "width") == 4);
    std.debug.assert(@offsetOf(livekit_video_encode_options_t, "height") == 8);
    std.debug.assert(@offsetOf(livekit_video_encode_options_t, "fps") == 12);
    std.debug.assert(@sizeOf(livekit_audio_encode_options_t) == 12);
    std.debug.assert(@offsetOf(livekit_audio_encode_options_t, "codec") == 0);
    std.debug.assert(@offsetOf(livekit_audio_encode_options_t, "sample_rate") == 4);
    std.debug.assert(@offsetOf(livekit_audio_encode_options_t, "channel_count") == 8);
    std.debug.assert(@sizeOf(livekit_pub_options_t) == 36);
    std.debug.assert(@offsetOf(livekit_pub_options_t, "kind") == 0);
    std.debug.assert(@offsetOf(livekit_pub_options_t, "video_encode") == 4);
    std.debug.assert(@offsetOf(livekit_pub_options_t, "audio_encode") == 20);
    std.debug.assert(@offsetOf(livekit_pub_options_t, "capturer") == 32);
    std.debug.assert(@sizeOf(livekit_sub_options_t) == 8);
    std.debug.assert(@offsetOf(livekit_sub_options_t, "kind") == 0);
    std.debug.assert(@offsetOf(livekit_sub_options_t, "renderer") == 4);
    std.debug.assert(@sizeOf(livekit_participant_info_t) == 24);
    std.debug.assert(@offsetOf(livekit_participant_info_t, "sid") == 0);
    std.debug.assert(@offsetOf(livekit_participant_info_t, "identity") == 4);
    std.debug.assert(@offsetOf(livekit_participant_info_t, "name") == 8);
    std.debug.assert(@offsetOf(livekit_participant_info_t, "metadata") == 12);
    std.debug.assert(@offsetOf(livekit_participant_info_t, "kind") == 16);
    std.debug.assert(@offsetOf(livekit_participant_info_t, "state") == 20);
    // total_length also pins the 8-byte alignment of u64 on Xtensa.
    std.debug.assert(@sizeOf(livekit_data_stream_options_t) == 24);
    std.debug.assert(@offsetOf(livekit_data_stream_options_t, "topic") == 0);
    std.debug.assert(@offsetOf(livekit_data_stream_options_t, "is_text") == 4);
    std.debug.assert(@offsetOf(livekit_data_stream_options_t, "total_length") == 8);
    std.debug.assert(@offsetOf(livekit_data_stream_options_t, "has_total_length") == 16);
    std.debug.assert(@sizeOf(livekit_data_payload_t) == 8);
    std.debug.assert(@offsetOf(livekit_data_payload_t, "bytes") == 0);
    std.debug.assert(@offsetOf(livekit_data_payload_t, "size") == 4);
    std.debug.assert(@sizeOf(livekit_data_received_t) == 16);
    std.debug.assert(@offsetOf(livekit_data_received_t, "payload") == 0);
    std.debug.assert(@offsetOf(livekit_data_received_t, "topic") == 8);
    std.debug.assert(@offsetOf(livekit_data_received_t, "sender_identity") == 12);
    std.debug.assert(@sizeOf(livekit_room_options_t) == 68);
    std.debug.assert(@offsetOf(livekit_room_options_t, "publish") == 0);
    std.debug.assert(@offsetOf(livekit_room_options_t, "subscribe") == 36);
    std.debug.assert(@offsetOf(livekit_room_options_t, "on_state_changed") == 44);
    std.debug.assert(@offsetOf(livekit_room_options_t, "on_rpc_result") == 48);
    std.debug.assert(@offsetOf(livekit_room_options_t, "on_data_received") == 52);
    std.debug.assert(@offsetOf(livekit_room_options_t, "on_room_info") == 56);
    std.debug.assert(@offsetOf(livekit_room_options_t, "on_participant_info") == 60);
    std.debug.assert(@offsetOf(livekit_room_options_t, "ctx") == 64);
    std.debug.assert(@sizeOf(livekit_data_publish_options_t) == 20);
    std.debug.assert(@offsetOf(livekit_data_publish_options_t, "payload") == 0);
    std.debug.assert(@offsetOf(livekit_data_publish_options_t, "topic") == 4);
    std.debug.assert(@offsetOf(livekit_data_publish_options_t, "lossy") == 8);
    std.debug.assert(@offsetOf(livekit_data_publish_options_t, "destination_identities") == 12);
    std.debug.assert(@offsetOf(livekit_data_publish_options_t, "destination_identities_count") == 16);

    // --- esp_capture ---
    std.debug.assert(@sizeOf(esp_capture_audio_aec_src_cfg_t) == 12);
    std.debug.assert(@offsetOf(esp_capture_audio_aec_src_cfg_t, "mic_layout") == 0);
    std.debug.assert(@offsetOf(esp_capture_audio_aec_src_cfg_t, "record_handle") == 4);
    std.debug.assert(@offsetOf(esp_capture_audio_aec_src_cfg_t, "channel") == 8);
    std.debug.assert(@offsetOf(esp_capture_audio_aec_src_cfg_t, "channel_mask") == 9);
    std.debug.assert(@offsetOf(esp_capture_audio_aec_src_cfg_t, "data_on_vad") == 10);
    std.debug.assert(@sizeOf(esp_capture_cfg_t) == 12);
    std.debug.assert(@offsetOf(esp_capture_cfg_t, "sync_mode") == 0);
    std.debug.assert(@offsetOf(esp_capture_cfg_t, "audio_src") == 4);
    std.debug.assert(@offsetOf(esp_capture_cfg_t, "video_src") == 8);
    std.debug.assert(@sizeOf(esp_capture_audio_dev_src_cfg_t) == 4);
    std.debug.assert(@offsetOf(esp_capture_audio_dev_src_cfg_t, "record_handle") == 0);
    std.debug.assert(@sizeOf(esp_capture_audio_info_t) == 12);
    std.debug.assert(@offsetOf(esp_capture_audio_info_t, "format_id") == 0);
    std.debug.assert(@offsetOf(esp_capture_audio_info_t, "sample_rate") == 4);
    std.debug.assert(@offsetOf(esp_capture_audio_info_t, "channel") == 8);
    std.debug.assert(@offsetOf(esp_capture_audio_info_t, "bits_per_sample") == 9);
    std.debug.assert(@sizeOf(esp_capture_stream_frame_t) == 16);
    std.debug.assert(@offsetOf(esp_capture_stream_frame_t, "stream_type") == 0);
    std.debug.assert(@offsetOf(esp_capture_stream_frame_t, "pts") == 4);
    std.debug.assert(@offsetOf(esp_capture_stream_frame_t, "data") == 8);
    std.debug.assert(@offsetOf(esp_capture_stream_frame_t, "size") == 12);
    std.debug.assert(@sizeOf(esp_capture_audio_src_iface_t) == 32);
    std.debug.assert(@offsetOf(esp_capture_audio_src_iface_t, "open") == 0);
    std.debug.assert(@offsetOf(esp_capture_audio_src_iface_t, "close") == 28);

    // --- espressif__usb_device_uac ---
    std.debug.assert(@sizeOf(uac_device_config_t) == 24);
    std.debug.assert(@offsetOf(uac_device_config_t, "skip_tinyusb_init") == 0);
    std.debug.assert(@offsetOf(uac_device_config_t, "output_cb") == 4);
    std.debug.assert(@offsetOf(uac_device_config_t, "input_cb") == 8);
    std.debug.assert(@offsetOf(uac_device_config_t, "set_mute_cb") == 12);
    std.debug.assert(@offsetOf(uac_device_config_t, "set_volume_cb") == 16);
    std.debug.assert(@offsetOf(uac_device_config_t, "cb_ctx") == 20);
}
