// Authenticated HTTP against the control room: POST /v1/sessions (per-device
// secret, block 1 of docs/implementation/11-fleet-adoption-control-room.md),
// a GET that carries the device credentials and captures one response header
// (the desired-config poll), and the enrolment that turns the organization
// secret into a device secret (RF-51). C because
// esp_http_client_config_t and cJSON are painful to bind from Zig.
#include "sebastian_fleet.h"

#include <stdio.h>
#include <string.h>
#include <strings.h>

#include "cJSON.h"
#include "esp_heap_caps.h"
#include "esp_http_client.h"
#include "esp_log.h"

static const char *TAG = "session_http";

// esp_http_client_get_header() reads the REQUEST headers; response headers only
// arrive through the event handler. This captures the one header we care about.
#define CAPTURED_HEADERS 4

typedef struct {
    const char *name[CAPTURED_HEADERS];
    char *out[CAPTURED_HEADERS];
    size_t size[CAPTURED_HEADERS];
} header_capture_t;

static esp_err_t on_http_event(esp_http_client_event_t *evt) {
    header_capture_t *cap = evt->user_data;
    if (evt->event_id != HTTP_EVENT_ON_HEADER || !cap || !evt->header_key || !evt->header_value) return ESP_OK;
    for (int i = 0; i < CAPTURED_HEADERS; i++) {
        if (cap->name[i] && cap->out[i] && strcasecmp(evt->header_key, cap->name[i]) == 0) {
            strlcpy(cap->out[i], evt->header_value, cap->size[i]);
        }
    }
    return ESP_OK;
}

static esp_http_client_handle_t open_client(const char *url, esp_http_client_method_t method,
                                            const char *device_id, const char *secret, header_capture_t *cap) {
    esp_http_client_config_t config = {
        .url = url,
        .method = method,
        .timeout_ms = 5000,
        .crt_bundle_attach = NULL, // the control room is plain HTTP on the LAN
        .event_handler = cap ? on_http_event : NULL,
        .user_data = cap,
    };
    esp_http_client_handle_t client = esp_http_client_init(&config);
    if (client == NULL) return NULL;
    if (device_id && device_id[0]) esp_http_client_set_header(client, "X-Device-Id", device_id);
    if (secret && secret[0]) esp_http_client_set_header(client, "X-Device-Secret", secret);
    return client;
}

int sebastian_http_get_auth(const char *url, const char *device_id, const char *secret,
                            const char *capture_header, char *hdr_out, size_t hdr_size,
                            char *out, size_t out_size, int *status) {
    return sebastian_http_get_auth2(url, device_id, secret, capture_header, hdr_out, hdr_size, NULL, NULL, 0, out, out_size, status);
}

int sebastian_http_get_auth2(const char *url, const char *device_id, const char *secret,
                             const char *header1, char *hdr1_out, size_t hdr1_size,
                             const char *header2, char *hdr2_out, size_t hdr2_size,
                             char *out, size_t out_size, int *status) {
    return sebastian_http_get_auth4(url, device_id, secret, header1, hdr1_out, hdr1_size, header2, hdr2_out, hdr2_size,
                                    NULL, NULL, 0, NULL, NULL, 0, out, out_size, status);
}

int sebastian_http_get_auth3(const char *url, const char *device_id, const char *secret,
                             const char *header1, char *hdr1_out, size_t hdr1_size,
                             const char *header2, char *hdr2_out, size_t hdr2_size,
                             const char *header3, char *hdr3_out, size_t hdr3_size,
                             char *out, size_t out_size, int *status) {
    return sebastian_http_get_auth4(url, device_id, secret, header1, hdr1_out, hdr1_size, header2, hdr2_out, hdr2_size,
                                    header3, hdr3_out, hdr3_size, NULL, NULL, 0, out, out_size, status);
}

int sebastian_http_get_auth4(const char *url, const char *device_id, const char *secret,
                             const char *header1, char *hdr1_out, size_t hdr1_size,
                             const char *header2, char *hdr2_out, size_t hdr2_size,
                             const char *header3, char *hdr3_out, size_t hdr3_size,
                             const char *header4, char *hdr4_out, size_t hdr4_size,
                             char *out, size_t out_size, int *status) {
    if (hdr1_out && hdr1_size) hdr1_out[0] = '\0';
    if (hdr2_out && hdr2_size) hdr2_out[0] = '\0';
    if (hdr3_out && hdr3_size) hdr3_out[0] = '\0';
    if (hdr4_out && hdr4_size) hdr4_out[0] = '\0';
    if (status) *status = 0;
    header_capture_t cap = {.name = {header1, header2, header3, header4},
                            .out = {hdr1_out, hdr2_out, hdr3_out, hdr4_out},
                            .size = {hdr1_size, hdr2_size, hdr3_size, hdr4_size}};
    const bool capturing = (header1 && hdr1_out && hdr1_size) || (header2 && hdr2_out && hdr2_size) ||
                           (header3 && hdr3_out && hdr3_size) || (header4 && hdr4_out && hdr4_size);
    esp_http_client_handle_t client = open_client(url, HTTP_METHOD_GET, device_id, secret, capturing ? &cap : NULL);
    if (client == NULL) return -1;
    int result;
    if (esp_http_client_open(client, 0) != ESP_OK) { result = -2; goto cleanup; }
    esp_http_client_fetch_headers(client);
    int code = esp_http_client_get_status_code(client);
    if (status) *status = code;
    if (code != 200) { result = -3; goto cleanup; }
    int read = esp_http_client_read_response(client, out, (int)out_size - 1);
    if (read < 0) { result = -4; goto cleanup; }
    out[read] = '\0';
    result = read;
cleanup:
    esp_http_client_close(client);
    esp_http_client_cleanup(client);
    return result;
}

// The wake clip travels as {"wakeClip":"<base64>"}, encoded on the fly from
// the PSRAM ring in small chunks: no copy of the clip, nothing in internal RAM.
static const char CLIP_PREFIX[] = "{\"wakeClip\":\"";
static const char CLIP_SUFFIX[] = "\"}";
#define B64_CHUNK 1024 // output bytes per write, a multiple of 4

typedef struct {
    esp_http_client_handle_t client;
    char *out;
    size_t used;
    uint8_t carry[3];
    size_t carried;
    bool ok;
} b64_writer_t;

static void b64_flush(b64_writer_t *w) {
    if (w->ok && w->used && esp_http_client_write(w->client, w->out, (int)w->used) != (int)w->used) w->ok = false;
    w->used = 0;
}

static void b64_quantum(b64_writer_t *w, const uint8_t in[3], size_t n) {
    static const char alphabet[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    const uint32_t v = ((uint32_t)in[0] << 16) | ((n > 1 ? (uint32_t)in[1] : 0) << 8) | (n > 2 ? in[2] : 0);
    w->out[w->used++] = alphabet[(v >> 18) & 63];
    w->out[w->used++] = alphabet[(v >> 12) & 63];
    w->out[w->used++] = n > 1 ? alphabet[(v >> 6) & 63] : '=';
    w->out[w->used++] = n > 2 ? alphabet[v & 63] : '=';
    if (w->used == B64_CHUNK) b64_flush(w);
}

static void b64_feed(b64_writer_t *w, const uint8_t *data, size_t len) {
    for (size_t i = 0; i < len && w->ok; i++) {
        w->carry[w->carried++] = data[i];
        if (w->carried == 3) {
            b64_quantum(w, w->carry, 3);
            w->carried = 0;
        }
    }
}

static size_t clip_body_len(size_t clip_bytes) {
    return sizeof(CLIP_PREFIX) - 1 + 4 * ((clip_bytes + 2) / 3) + sizeof(CLIP_SUFFIX) - 1;
}

static bool write_clip_body(esp_http_client_handle_t client, const int16_t *clip1, size_t n1,
                            const int16_t *clip2, size_t n2) {
    b64_writer_t w = {.client = client, .ok = true};
    w.out = heap_caps_malloc(B64_CHUNK, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (!w.out) return false;
    const int prefix = (int)sizeof(CLIP_PREFIX) - 1;
    w.ok = esp_http_client_write(client, CLIP_PREFIX, prefix) == prefix;
    b64_feed(&w, (const uint8_t *)clip1, n1 * sizeof(int16_t));
    b64_feed(&w, (const uint8_t *)clip2, n2 * sizeof(int16_t));
    if (w.ok && w.carried) b64_quantum(&w, w.carry, w.carried);
    b64_flush(&w);
    heap_caps_free(w.out);
    const int suffix = (int)sizeof(CLIP_SUFFIX) - 1;
    return w.ok && esp_http_client_write(client, CLIP_SUFFIX, suffix) == suffix;
}

int sebastian_session_create(const char *base_url, const char *device_id, const char *secret,
                             const char *json_body,
                             const int16_t *clip1, size_t clip1_len, const int16_t *clip2, size_t clip2_len,
                             char *url_out, size_t url_size, char *token_out, size_t token_size,
                             bool *listen_out) {
    char url[300];
    snprintf(url, sizeof(url), "%s/v1/sessions", base_url);
    esp_http_client_handle_t client = open_client(url, HTTP_METHOD_POST, device_id, secret, NULL);
    if (client == NULL) return -1;
    const size_t clip_bytes = json_body ? 0 : (clip1_len + clip2_len) * sizeof(int16_t);
    const size_t body_len = json_body ? strlen(json_body) : (clip_bytes ? clip_body_len(clip_bytes) : 0);
    if (body_len) esp_http_client_set_header(client, "Content-Type", "application/json");

    int result;
    static char body[1536]; // JSON with a ~500 B JWT; static: internal RAM is scarce
    if (esp_http_client_open(client, (int)body_len) != ESP_OK) { result = -2; goto cleanup; }
    if (json_body && body_len && esp_http_client_write(client, json_body, (int)body_len) != (int)body_len) { result = -2; goto cleanup; }
    if (clip_bytes && !write_clip_body(client, clip1, clip1_len, clip2, clip2_len)) {
        ESP_LOGE(TAG, "POST /v1/sessions: wake clip write failed");
        result = -2;
        goto cleanup;
    }
    esp_http_client_fetch_headers(client);
    int code = esp_http_client_get_status_code(client);
    if (code != 201) {
        ESP_LOGE(TAG, "POST /v1/sessions -> HTTP %d", code);
        result = code > 0 ? code : -3;
        goto cleanup;
    }
    int read = esp_http_client_read_response(client, body, sizeof(body) - 1);
    if (read <= 0) { result = -4; goto cleanup; }
    body[read] = '\0';

    cJSON *root = cJSON_Parse(body);
    const cJSON *server_url = root ? cJSON_GetObjectItem(root, "serverUrl") : NULL;
    const cJSON *token = root ? cJSON_GetObjectItem(root, "token") : NULL;
    if (!cJSON_IsString(server_url) || !cJSON_IsString(token) ||
        strlen(server_url->valuestring) >= url_size || strlen(token->valuestring) >= token_size) {
        cJSON_Delete(root);
        ESP_LOGE(TAG, "session response malformed");
        result = -5;
        goto cleanup;
    }
    strlcpy(url_out, server_url->valuestring, url_size);
    strlcpy(token_out, token->valuestring, token_size);
    if (listen_out) {
        // Only when the server says it: the caller holds the default for the
        // kind of session (open for a conversation, closed for an announcement).
        const cJSON *listen = cJSON_GetObjectItem(root, "listen");
        if (cJSON_IsBool(listen)) *listen_out = cJSON_IsTrue(listen);
    }
    cJSON_Delete(root);
    result = 0;
cleanup:
    esp_http_client_close(client);
    esp_http_client_cleanup(client);
    return result;
}

int sebastian_report_running_config(const char *base_url, const char *device_id, const char *secret) {
    char *body = sebastian_config_dump_json();
    if (!body) return -7;
    static char url[300]; // static: called from the 4 KB poll task
    snprintf(url, sizeof(url), "%s/v1/devices/%s/running-config", base_url, device_id);
    esp_http_client_handle_t client = open_client(url, HTTP_METHOD_PUT, device_id, secret, NULL);
    int result;
    if (client == NULL) { result = -1; goto done; }
    esp_http_client_set_header(client, "Content-Type", "application/json");
    const int len = (int)strlen(body);
    if (esp_http_client_open(client, len) != ESP_OK) { result = -2; goto cleanup; }
    if (esp_http_client_write(client, body, len) != len) { result = -2; goto cleanup; }
    esp_http_client_fetch_headers(client);
    const int code = esp_http_client_get_status_code(client);
    result = code == 204 ? 0 : (code > 0 ? code : -3);
cleanup:
    esp_http_client_close(client);
    esp_http_client_cleanup(client);
done:
    sebastian_config_dump_free(body);
    return result;
}

static bool json_string_field(const char *body, const char *field, char *out, size_t out_size) {
    cJSON *root = cJSON_Parse(body);
    const cJSON *item = root ? cJSON_GetObjectItem(root, field) : NULL;
    const bool ok = cJSON_IsString(item) && strlen(item->valuestring) < out_size;
    if (ok) strlcpy(out, item->valuestring, out_size);
    cJSON_Delete(root);
    return ok;
}

int sebastian_enroll(const char *base_url, const char *device_id, const char *org_secret, const char *device_secret) {
    static char body[512]; // static: internal RAM is scarce, the poll task stack is 4 KB
    char url[300];
    snprintf(url, sizeof(url), "%s/v1/devices/%s/enroll", base_url, device_id);

    int status = 0;
    int n = sebastian_http_get_auth(url, device_id, NULL, NULL, NULL, 0, body, sizeof(body), &status);
    if (n < 0) return status > 0 ? status : n;
    char nonce[65];
    if (!json_string_field(body, "nonce", nonce, sizeof(nonce))) return -5;
    char mac[65];
    if (!sebastian_hmac_sha256_hex(org_secret, nonce, device_id, mac)) return -6;
    int len = snprintf(body, sizeof(body), "{\"nonce\":\"%s\",\"mac\":\"%s\",\"deviceSecret\":\"%s\"}", nonce, mac, device_secret);
    if (len <= 0 || len >= (int)sizeof(body)) return -6;

    esp_http_client_handle_t client = open_client(url, HTTP_METHOD_POST, device_id, NULL, NULL);
    if (client == NULL) return -1;
    esp_http_client_set_header(client, "Content-Type", "application/json");
    int result;
    if (esp_http_client_open(client, len) != ESP_OK) { result = -2; goto cleanup; }
    if (esp_http_client_write(client, body, len) != len) { result = -2; goto cleanup; }
    esp_http_client_fetch_headers(client);
    int code = esp_http_client_get_status_code(client);
    if (code != 201) {
        ESP_LOGW(TAG, "POST %s -> HTTP %d", url, code);
        result = code > 0 ? code : -3;
        goto cleanup;
    }
    result = 0;
cleanup:
    esp_http_client_close(client);
    esp_http_client_cleanup(client);
    return result;
}

int sebastian_report_meeting(const char *base_url, const char *device_id, const char *secret,
                             const char *meeting_id, const char *state, const char *reason) {
    static char url[300];  // static: called from the app task with modest stack
    static char body[160];
    snprintf(url, sizeof(url), "%s/v1/devices/%s/meeting", base_url, device_id);
    if (reason && reason[0]) {
        snprintf(body, sizeof(body), "{\"meetingId\":\"%s\",\"state\":\"%s\",\"reason\":\"%s\"}", meeting_id, state, reason);
    } else {
        snprintf(body, sizeof(body), "{\"meetingId\":\"%s\",\"state\":\"%s\"}", meeting_id, state);
    }
    esp_http_client_handle_t client = open_client(url, HTTP_METHOD_PUT, device_id, secret, NULL);
    if (client == NULL) return -1;
    esp_http_client_set_header(client, "Content-Type", "application/json");
    const int len = (int)strlen(body);
    int result;
    if (esp_http_client_open(client, len) != ESP_OK) { result = -2; goto cleanup; }
    if (esp_http_client_write(client, body, len) != len) { result = -2; goto cleanup; }
    esp_http_client_fetch_headers(client);
    const int code = esp_http_client_get_status_code(client);
    result = code == 204 ? 0 : (code > 0 ? code : -3);
    if (result != 0) ESP_LOGW(TAG, "PUT /v1/devices/%s/meeting (%s) -> HTTP %d", device_id, state, code);
cleanup:
    esp_http_client_close(client);
    esp_http_client_cleanup(client);
    return result;
}

int sebastian_request_meeting(const char *base_url, const char *device_id, const char *secret,
                              char *id_out, size_t id_size) {
    static char url[300];
    static char body[512];
    snprintf(url, sizeof(url), "%s/v1/devices/%s/meetings", base_url, device_id);
    esp_http_client_handle_t client = open_client(url, HTTP_METHOD_POST, device_id, secret, NULL);
    if (client == NULL) return -1;
    int result;
    if (esp_http_client_open(client, 0) != ESP_OK) { result = -2; goto cleanup; }
    esp_http_client_fetch_headers(client);
    const int code = esp_http_client_get_status_code(client);
    if (code != 202) {
        ESP_LOGW(TAG, "POST /v1/devices/%s/meetings -> HTTP %d", device_id, code);
        result = code > 0 ? code : -3;
        goto cleanup;
    }
    const int read = esp_http_client_read_response(client, body, sizeof(body) - 1);
    if (read <= 0) { result = -4; goto cleanup; }
    body[read] = '\0';
    cJSON *root = cJSON_Parse(body);
    const cJSON *id = root ? cJSON_GetObjectItem(root, "id") : NULL;
    if (!cJSON_IsString(id) || strlen(id->valuestring) >= id_size) {
        cJSON_Delete(root);
        result = -5;
        goto cleanup;
    }
    strlcpy(id_out, id->valuestring, id_size);
    cJSON_Delete(root);
    result = 0;
cleanup:
    esp_http_client_close(client);
    esp_http_client_cleanup(client);
    return result;
}
