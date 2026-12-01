//! Opens a LiveKit session for this unit: POST /v1/sessions on the control
//! room, authenticated with the device secret (fleet block 1, RF-12). The
//! server answers with the LiveKit URL and a fresh access token that carries
//! the agent dispatch, so nothing static is embedded in the firmware.
//!
//! The control room's origin is derived from the provisioned token URL — the
//! only server URL the unit stores.

const std = @import("std");
const c = @import("csdk.zig");
const control = @import("control.zig");
const pre_roll = @import("pre_roll.zig");
const url_core = @import("core/url_core.zig");

const log = std.log.scoped(.token);

// JWTs run ~300-500 bytes; give generous headroom.
var url_buf: [256]u8 = undefined;
var token_buf: [1280]u8 = undefined;
var token_server_url: [256]u8 = undefined;
var origin_z: [256]u8 = undefined;
var secret_buf: [129]u8 = undefined;
var id_z: [13]u8 = undefined;
var body_buf: [96]u8 = undefined;

pub const Connection = struct {
    server_url: [*:0]const u8,
    token: [*:0]const u8,
    /// Open the mic; false for an announcement that only speaks.
    listen: bool = true,
};

pub const Error = error{ HttpFailed, Unprovisioned };

/// Open a session and return the LiveKit URL + token as null-terminated
/// strings. They reference module-static buffers valid until the next fetch()
/// — connect immediately, don't stash them across sessions.
/// A conversation opened by the wake word carries its wake clip: the server
/// keeps it for the agent, which re-verifies the fire on the whole word.
pub fn fetch() Error!Connection {
    return fetchWith(null, true, pre_roll.wakeClip());
}

/// A meeting session (design 14 §3.2): the server dispatches the agent in
/// meeting mode for `meeting_id`.
pub fn fetchMeeting(meeting_id: []const u8) Error!Connection {
    const body = std.fmt.bufPrintZ(&body_buf, "{{\"kind\":\"meeting\",\"meetingId\":\"{s}\"}}", .{meeting_id}) catch return error.HttpFailed;
    return fetchWith(body.ptr, true, null);
}

/// An announcement the control room ordered: the server dispatches the agent
/// to say it and answers whether to open the mic for a reply.
pub fn fetchAnnouncement(announcement_id: []const u8) Error!Connection {
    const body = std.fmt.bufPrintZ(&body_buf, "{{\"kind\":\"announce\",\"announcementId\":\"{s}\"}}", .{announcement_id}) catch return error.HttpFailed;
    // Fail closed: without the server's word, an announcement only speaks.
    return fetchWith(body.ptr, false, null);
}

/// A playback the control room put the unit in: the room of that playback,
/// only to listen (no agent, no microphone). error.Off when the control room
/// says the playback is not on any more.
pub fn fetchPlayback(playback_id: []const u8) (Error || error{Off})!Connection {
    const body = std.fmt.bufPrintZ(&body_buf, "{{\"kind\":\"playback\",\"playbackId\":\"{s}\"}}", .{playback_id}) catch return error.HttpFailed;
    return fetchWith(body.ptr, false, null) catch |err| switch (err) {
        error.HttpFailed => if (last_status == 404) error.Off else error.HttpFailed,
        else => err,
    };
}

/// HTTP status of the last failed POST /v1/sessions (0 = no answer).
var last_status: c_int = 0;

fn fetchWith(body: ?[*:0]const u8, default_listen: bool, clip: ?pre_roll.Clip) Error!Connection {
    last_status = 0;
    if (!c.sebastian_get_token_url(&token_server_url, token_server_url.len)) {
        log.err("no control room URL in NVS — device unprovisioned", .{});
        return error.Unprovisioned;
    }
    if (!c.sebastian_get_device_secret(&secret_buf, secret_buf.len) or !control.deviceId(&id_z)) {
        log.err("no device secret — the unit cannot open sessions until adopted", .{});
        return error.Unprovisioned;
    }
    const o = url_core.origin(std.mem.sliceTo(&token_server_url, 0));
    const origin = std.fmt.bufPrintZ(&origin_z, "{s}", .{o}) catch return error.HttpFailed;
    var listen = default_listen;
    const run1: []const i16 = if (clip) |k| k.first else &.{};
    const run2: []const i16 = if (clip) |k| k.second else &.{};
    const rc = c.sebastian_session_create(origin.ptr, @ptrCast(&id_z), @ptrCast(&secret_buf), body, run1.ptr, run1.len, run2.ptr, run2.len, &url_buf, url_buf.len, &token_buf, token_buf.len, &listen);
    last_status = if (rc > 0) rc else 0;
    if (rc != 0) {
        log.err("POST /v1/sessions failed (rc={d}) — is this unit adopted by {s}?", .{ rc, origin });
        return error.HttpFailed;
    }
    log.info("session created as {s} ({d}B token, wake clip {d} ms) for {s}", .{ std.mem.sliceTo(&id_z, 0), std.mem.sliceTo(&token_buf, 0).len, (run1.len + run2.len) * 1000 / pre_roll.SAMPLE_RATE, std.mem.sliceTo(&url_buf, 0) });
    return .{ .server_url = @ptrCast(&url_buf), .token = @ptrCast(&token_buf), .listen = listen };
}
