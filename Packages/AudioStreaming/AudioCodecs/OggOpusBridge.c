// Lo-Bit addition to AudioStreaming (MIT). Ogg Opus decoding.

#include "include/OggOpusBridge.h"

#include <limits.h>
#include <pthread.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <ogg/ogg.h>
#include <opus/opus.h>
#include <opus/opus_multistream.h>

#define OO_MAX_CHANNELS 8
#define OO_MAX_FRAME_SAMPLES 5760
#define OO_SEEK_PREROLL 3840
#define OO_DEFAULT_PLC_FRAMES 960

enum {
    OO_STATE_HEADER = 0,
    OO_STATE_TAGS = 1,
    OO_STATE_PLAYING = 2,
    OO_STATE_NOT_OPUS = -1,
    OO_STATE_UNSUPPORTED = -2
};

struct OOStream {
    pthread_mutex_t mutex;

    ogg_sync_state sync;
    int sync_inited;

    ogg_stream_state stream_state;
    int stream_inited;
    int stream_serial;
    int serial_known;

    int state;
    int eof;
    int finished;
    int fatal_error;

    // Header fields from OpusHead
    int channels;
    int pre_skip;
    int output_gain_q8;
    int mapping_family;

    OpusMSDecoder *decoder;

    // Input accounting
    size_t buffered;
    uint8_t prefix[4];
    size_t prefix_len;
    int prefix_checked;

    // Seeking / resynchronisation
    int after_seek;

    // PCM output timeline
    int64_t total_decoded;
    int64_t granule_base;
    int granule_base_known;
    int64_t discard_remaining;
    int64_t last_granule;

    // Pending interleaved PCM
    float *pcm;
    int pcm_cap;      // capacity in frames
    int pcm_frames;   // valid frames, starting at pcm_pos
    int pcm_pos;      // frames already returned to the caller

    // Interleaved decode scratch
    float decode_buf[OO_MAX_FRAME_SAMPLES * OO_MAX_CHANNELS];
};

static int oo_parse_opus_head(struct OOStream *s, const unsigned char *p, long len) {
    if (len < 19) return OO_STATE_UNSUPPORTED;

    unsigned int version = (unsigned int)p[8];
    if ((version & 0xF0u) != 0 || (version & 0x0Fu) == 0) return OO_STATE_UNSUPPORTED;

    int channels = (int)p[9];
    if (channels < 1 || channels > OO_MAX_CHANNELS) return OO_STATE_UNSUPPORTED;

    int pre_skip = (int)p[10] | ((int)p[11] << 8);

    int gain_u = (int)p[16] | ((int)p[17] << 8);
    int gain = (gain_u & 0x8000) ? (gain_u - 0x10000) : gain_u;

    int family = (int)p[18];
    int nstreams = 0;
    int coupled = 0;
    unsigned char mapping[OO_MAX_CHANNELS];
    memset(mapping, 0, sizeof(mapping));

    if (family == 0) {
        if (channels > 2) return OO_STATE_UNSUPPORTED;
        nstreams = 1;
        coupled = channels - 1;
        mapping[0] = 0;
        if (channels == 2) mapping[1] = 1;
    } else if (family == 1) {
        if (len < 21 + (long)channels) return OO_STATE_UNSUPPORTED;
        int n = (int)p[19];
        int m = (int)p[20];
        if (n < 1 || m > n || n + m > 255) return OO_STATE_UNSUPPORTED;
        int total = n + m;
        for (int i = 0; i < channels; i++) {
            unsigned int idx = (unsigned int)p[21 + i];
            if (idx != 255u && (int)idx >= total) return OO_STATE_UNSUPPORTED;
            mapping[i] = (unsigned char)idx;
        }
        nstreams = n;
        coupled = m;
    } else {
        // Mapping family 255 (and reserved families 2...254) are not supported.
        return OO_STATE_UNSUPPORTED;
    }

    int err = OPUS_OK;
    OpusMSDecoder *decoder = opus_multistream_decoder_create(
        48000, channels, nstreams, coupled, mapping, &err
    );
    if (!decoder || err != OPUS_OK) {
        if (decoder) opus_multistream_decoder_destroy(decoder);
        return OO_STATE_UNSUPPORTED;
    }

    if (gain != 0) {
        (void)opus_multistream_decoder_ctl(decoder, OPUS_SET_GAIN(gain));
    }

    s->decoder = decoder;
    s->channels = channels;
    s->pre_skip = pre_skip;
    s->output_gain_q8 = gain;
    s->mapping_family = family;
    s->discard_remaining = (int64_t)pre_skip;
    s->total_decoded = 0;
    s->granule_base = 0;
    s->granule_base_known = 0;
    s->last_granule = -1;
    return 0;
}

static int oo_append_pcm(struct OOStream *s, const float *src, int frames) {
    if (frames <= 0) return 0;
    int channels = s->channels;
    if (channels <= 0) return -1;

    if (s->pcm_pos > 0) {
        int available = s->pcm_frames - s->pcm_pos;
        if (available <= 0) {
            s->pcm_pos = 0;
            s->pcm_frames = 0;
        } else if (s->pcm_frames + frames > s->pcm_cap) {
            memmove(s->pcm, s->pcm + (size_t)s->pcm_pos * (size_t)channels,
                    (size_t)available * (size_t)channels * sizeof(float));
            s->pcm_frames = available;
            s->pcm_pos = 0;
        }
    }

    if (s->pcm_frames + frames > s->pcm_cap) {
        int new_cap = s->pcm_cap > 0 ? s->pcm_cap : 4096;
        while (new_cap < s->pcm_frames + frames) {
            if (new_cap > INT_MAX / 2) return -1;
            new_cap *= 2;
        }
        float *grown = (float *)realloc(
            s->pcm, (size_t)new_cap * (size_t)channels * sizeof(float)
        );
        if (!grown) return -1;
        s->pcm = grown;
        s->pcm_cap = new_cap;
    }

    memcpy(
        s->pcm + (size_t)s->pcm_frames * (size_t)channels,
        src,
        (size_t)frames * (size_t)channels * sizeof(float)
    );
    s->pcm_frames += frames;
    return 0;
}

static void oo_trim_pending_tail(struct OOStream *s, int64_t frames) {
    if (frames <= 0) return;
    int available = s->pcm_frames - s->pcm_pos;
    if (available <= 0) return;
    int remove = frames >= (int64_t)available ? available : (int)frames;
    s->pcm_frames -= remove;
    if (s->pcm_frames <= s->pcm_pos) {
        s->pcm_frames = 0;
        s->pcm_pos = 0;
    }
}

// Takes decoded frames from decode_buf, applies front discard (pre_skip / seek
// pre-roll) and end trimming, and appends the remaining frames to pending PCM.
static int oo_emit_frames(struct OOStream *s, int frames, int64_t trim_total) {
    if (frames <= 0) return 0;

    int64_t previous = s->total_decoded;
    int64_t next = previous + (int64_t)frames;
    int64_t keep_end = next;
    if (trim_total >= 0 && keep_end > trim_total) keep_end = trim_total;
    if (keep_end < previous) keep_end = previous;

    int kept = (int)(keep_end - previous);
    if (kept > frames) kept = frames;
    if (kept < 0) kept = 0;
    s->total_decoded = previous + (int64_t)kept;

    int drop = 0;
    if (s->discard_remaining > 0 && kept > 0) {
        if (s->discard_remaining >= (int64_t)kept) {
            drop = kept;
            s->discard_remaining -= (int64_t)kept;
        } else {
            drop = (int)s->discard_remaining;
            s->discard_remaining = 0;
        }
    }

    int emit = kept - drop;
    if (emit > 0) {
        const float *src = s->decode_buf + (size_t)drop * (size_t)s->channels;
        if (oo_append_pcm(s, src, emit) != 0) return -1;
    }
    return 0;
}

static int oo_decode_plc(struct OOStream *s, int plc_frames, int64_t trim_total) {
    if (!s->decoder) return -1;
    int frames = opus_multistream_decode_float(
        s->decoder, NULL, 0, s->decode_buf, plc_frames, 0
    );
    if (frames <= 0) return -1;
    return oo_emit_frames(s, frames, trim_total);
}

static int oo_decode_audio(struct OOStream *s,
                           const unsigned char *data,
                           long bytes,
                           int64_t trim_total) {
    if (!s->decoder) return -1;

    int frames = -1;
    int valid_len = (data != NULL && bytes > 0 && bytes <= (long)INT32_MAX);
    if (valid_len) {
        frames = opus_multistream_decode_float(
            s->decoder, data, (opus_int32)bytes, s->decode_buf,
            OO_MAX_FRAME_SAMPLES, 0
        );
    }

    if (frames <= 0) {
        // Corrupt packet: conceal it with PLC for the packet duration, or 20 ms.
        int plc_frames = OO_DEFAULT_PLC_FRAMES;
        if (valid_len) {
            int n = opus_packet_get_nb_samples(data, (opus_int32)bytes, 48000);
            if (n >= 120 && n <= OO_MAX_FRAME_SAMPLES && (n % 120) == 0) {
                plc_frames = n;
            }
        }
        frames = opus_multistream_decode_float(
            s->decoder, NULL, 0, s->decode_buf, plc_frames, 0
        );
        if (frames <= 0) return -1;
    }

    return oo_emit_frames(s, frames, trim_total);
}

static void oo_drain_packets(struct OOStream *s, int64_t page_granule) {
    int page_had_audio = 0;
    int64_t trim_total = -1;
    if (s->state == OO_STATE_PLAYING && s->granule_base_known && page_granule >= 0) {
        trim_total = page_granule - s->granule_base;
        if (trim_total < 0) trim_total = 0;
    }

    for (;;) {
        if (s->fatal_error) break;

        ogg_packet packet;
        int r = ogg_stream_packetout(&s->stream_state, &packet);
        if (r == 0) break;
        if (r < 0) {
            // Hole in the logical stream: conceal one packet with PLC.
            if (s->state == OO_STATE_PLAYING && s->decoder) {
                if (trim_total < 0 && s->granule_base_known && page_granule >= 0) {
                    trim_total = page_granule - s->granule_base;
                    if (trim_total < 0) trim_total = 0;
                }
                if (oo_decode_plc(s, OO_DEFAULT_PLC_FRAMES, trim_total) != 0) {
                    s->fatal_error = 1;
                    break;
                }
                page_had_audio = 1;
            }
            continue;
        }

        if (s->state == OO_STATE_HEADER) {
            if (packet.bytes < 8 || packet.packet == NULL ||
                memcmp(packet.packet, "OpusHead", 8) != 0) {
                s->state = OO_STATE_NOT_OPUS;
                break;
            }
            int rc = oo_parse_opus_head(s, packet.packet, packet.bytes);
            if (rc != 0) {
                s->state = rc;
                break;
            }
            s->state = OO_STATE_TAGS;
            continue;
        }

        if (s->state == OO_STATE_TAGS) {
            if (packet.packet != NULL && packet.bytes >= 8 &&
                memcmp(packet.packet, "OpusTags", 8) == 0) {
                s->state = OO_STATE_PLAYING;
                continue;
            }
            // No OpusTags packet: treat this packet as the first audio packet.
            s->state = OO_STATE_PLAYING;
        }

        if (s->state != OO_STATE_PLAYING) break;

        if (s->after_seek && packet.packet != NULL && packet.bytes >= 8) {
            if (memcmp(packet.packet, "OpusHead", 8) == 0 ||
                memcmp(packet.packet, "OpusTags", 8) == 0) {
                continue;
            }
        }
        if (s->after_seek) s->after_seek = 0;

        if (trim_total < 0 && s->granule_base_known && page_granule >= 0) {
            trim_total = page_granule - s->granule_base;
            if (trim_total < 0) trim_total = 0;
        }

        if (oo_decode_audio(s, packet.packet, packet.bytes, trim_total) != 0) {
            s->fatal_error = 1;
            break;
        }
        page_had_audio = 1;
    }

    if (s->state == OO_STATE_PLAYING && !s->fatal_error && page_granule >= 0) {
        if (!s->granule_base_known && page_had_audio) {
            if (page_granule >= s->total_decoded) {
                s->granule_base = page_granule - s->total_decoded;
                s->granule_base_known = 1;
            } else {
                // Single-page stream with end trimming: keep only up to the granule.
                s->granule_base = 0;
                s->granule_base_known = 1;
                int64_t excess = s->total_decoded - page_granule;
                oo_trim_pending_tail(s, excess);
                s->total_decoded = page_granule;
            }
        }
        if (page_had_audio) {
            s->last_granule = page_granule;
        }
    }
}

static int oo_process_next_page(struct OOStream *s) {
    if (!s->sync_inited) return 0;

    for (;;) {
        if (s->state < 0 || s->finished || s->fatal_error) return 0;

        ogg_page page;
        long r = ogg_sync_pageseek(&s->sync, &page);
        if (r > 0) {
            size_t consumed = (size_t)r;
            s->buffered = s->buffered >= consumed ? s->buffered - consumed : 0;

            int serial = ogg_page_serialno(&page);
            if (!s->serial_known) {
                if (!ogg_page_bos(&page)) {
                    s->state = OO_STATE_NOT_OPUS;
                    return 1;
                }
                if (ogg_stream_init(&s->stream_state, serial) != 0) {
                    s->state = OO_STATE_UNSUPPORTED;
                    return 1;
                }
                s->stream_inited = 1;
                s->stream_serial = serial;
                s->serial_known = 1;
            } else if (serial != s->stream_serial) {
                continue;
            }

            if (ogg_stream_pagein(&s->stream_state, &page) != 0) {
                continue;
            }

            int64_t page_granule = ogg_page_granulepos(&page);
            int page_eos = ogg_page_eos(&page);
            oo_drain_packets(s, page_granule);
            if (page_eos) s->finished = 1;
            return 1;
        } else if (r == 0) {
            if (s->eof) s->finished = 1;
            return 0;
        } else {
            size_t skipped = (size_t)(-r);
            s->buffered = s->buffered >= skipped ? s->buffered - skipped : 0;
            continue;
        }
    }
}

static void oo_advance_headers(struct OOStream *s) {
    while (s->state == OO_STATE_HEADER || s->state == OO_STATE_TAGS) {
        if (!oo_process_next_page(s)) break;
        if (s->fatal_error) break;
    }
    if (s->state == OO_STATE_HEADER && s->finished) {
        s->state = OO_STATE_NOT_OPUS;
    } else if (s->state == OO_STATE_TAGS && s->finished) {
        s->state = OO_STATE_UNSUPPORTED;
    }
}

OOStreamRef OOStreamCreate(void) {
    struct OOStream *s = (struct OOStream *)calloc(1, sizeof(struct OOStream));
    if (!s) return NULL;
    pthread_mutex_init(&s->mutex, NULL);
    if (ogg_sync_init(&s->sync) != 0) {
        pthread_mutex_destroy(&s->mutex);
        free(s);
        return NULL;
    }
    s->sync_inited = 1;
    s->state = OO_STATE_HEADER;
    s->last_granule = -1;
    return (OOStreamRef)s;
}

void OOStreamDestroy(OOStreamRef sr) {
    struct OOStream *s = (struct OOStream *)sr;
    if (!s) return;
    pthread_mutex_lock(&s->mutex);
    if (s->decoder) {
        opus_multistream_decoder_destroy(s->decoder);
        s->decoder = NULL;
    }
    if (s->stream_inited) {
        ogg_stream_clear(&s->stream_state);
        s->stream_inited = 0;
    }
    if (s->sync_inited) {
        ogg_sync_clear(&s->sync);
        s->sync_inited = 0;
    }
    if (s->pcm) {
        free(s->pcm);
        s->pcm = NULL;
    }
    pthread_mutex_unlock(&s->mutex);
    pthread_mutex_destroy(&s->mutex);
    free(s);
}

int OOStreamPush(OOStreamRef sr, const uint8_t *data, size_t len) {
    struct OOStream *s = (struct OOStream *)sr;
    if (!s) return -1;
    if (len > 0 && !data) return -1;

    pthread_mutex_lock(&s->mutex);
    if (s->state < 0) {
        int err = s->state;
        pthread_mutex_unlock(&s->mutex);
        return err;
    }
    if (len == 0) {
        pthread_mutex_unlock(&s->mutex);
        return 0;
    }

    // Bytes before the first page (e.g. an ID3 tag) are skipped by ogg_sync_pageseek.
    size_t offset = 0;
    while (offset < len) {
        size_t remaining = len - offset;
        size_t chunk_size = remaining > (size_t)(1u << 30) ? (size_t)(1u << 30) : remaining;
        long chunk = (long)chunk_size;
        char *buf = ogg_sync_buffer(&s->sync, chunk);
        if (!buf) {
            pthread_mutex_unlock(&s->mutex);
            return -1;
        }
        memcpy(buf, data + offset, chunk_size);
        if (ogg_sync_wrote(&s->sync, chunk) != 0) {
            pthread_mutex_unlock(&s->mutex);
            return -1;
        }
        s->buffered += chunk_size;
        offset += chunk_size;
    }

    pthread_mutex_unlock(&s->mutex);
    return 0;
}

void OOStreamMarkEOF(OOStreamRef sr) {
    struct OOStream *s = (struct OOStream *)sr;
    if (!s) return;
    pthread_mutex_lock(&s->mutex);
    s->eof = 1;
    pthread_mutex_unlock(&s->mutex);
}

size_t OOStreamBufferedBytes(OOStreamRef sr) {
    struct OOStream *s = (struct OOStream *)sr;
    if (!s) return 0;
    pthread_mutex_lock(&s->mutex);
    size_t n = s->buffered;
    pthread_mutex_unlock(&s->mutex);
    return n;
}

int OOStreamGetInfo(OOStreamRef sr, OOStreamInfo *out_info) {
    struct OOStream *s = (struct OOStream *)sr;
    if (!s) return -1;

    pthread_mutex_lock(&s->mutex);
    if (s->state == OO_STATE_HEADER || s->state == OO_STATE_TAGS) {
        oo_advance_headers(s);
    }

    int result;
    if (s->state == OO_STATE_PLAYING) {
        if (out_info) {
            out_info->channels = s->channels;
            out_info->pre_skip = s->pre_skip;
            out_info->output_gain_q8 = s->output_gain_q8;
            out_info->mapping_family = s->mapping_family;
        }
        result = 1;
    } else if (s->state < 0) {
        result = s->state;
    } else {
        result = 0;
    }
    pthread_mutex_unlock(&s->mutex);
    return result;
}

long OOStreamReadFloat(OOStreamRef sr, float *dst, int max_frames) {
    struct OOStream *s = (struct OOStream *)sr;
    if (!s || !dst || max_frames <= 0) return -1;

    pthread_mutex_lock(&s->mutex);
    if (s->state == OO_STATE_HEADER || s->state == OO_STATE_TAGS) {
        oo_advance_headers(s);
    }
    if (s->state < 0) {
        int err = s->state;
        pthread_mutex_unlock(&s->mutex);
        return (long)err;
    }
    if (s->state != OO_STATE_PLAYING) {
        pthread_mutex_unlock(&s->mutex);
        return 0;
    }
    if (s->fatal_error) {
        pthread_mutex_unlock(&s->mutex);
        return -1;
    }

    int available = s->pcm_frames - s->pcm_pos;
    while (available <= 0 && !s->finished && !s->fatal_error) {
        if (!oo_process_next_page(s)) break;
        available = s->pcm_frames - s->pcm_pos;
    }
    if (s->fatal_error) {
        pthread_mutex_unlock(&s->mutex);
        return -1;
    }
    if (available <= 0) {
        pthread_mutex_unlock(&s->mutex);
        return 0;
    }

    int frames = available < max_frames ? available : max_frames;
    int channels = s->channels;
    memcpy(
        dst,
        s->pcm + (size_t)s->pcm_pos * (size_t)channels,
        (size_t)frames * (size_t)channels * sizeof(float)
    );
    s->pcm_pos += frames;
    if (s->pcm_pos >= s->pcm_frames) {
        s->pcm_pos = 0;
        s->pcm_frames = 0;
    }
    pthread_mutex_unlock(&s->mutex);
    return (long)frames;
}

void OOStreamResetForSeek(OOStreamRef sr) {
    struct OOStream *s = (struct OOStream *)sr;
    if (!s) return;

    pthread_mutex_lock(&s->mutex);
    if (s->sync_inited) ogg_sync_reset(&s->sync);
    if (s->stream_inited) {
        if (s->serial_known) {
            ogg_stream_reset_serialno(&s->stream_state, s->stream_serial);
        } else {
            ogg_stream_reset(&s->stream_state);
        }
    }
    s->buffered = 0;
    s->eof = 0;
    s->finished = 0;
    s->fatal_error = 0;
    s->pcm_frames = 0;
    s->pcm_pos = 0;
    s->total_decoded = 0;
    s->granule_base = 0;
    s->granule_base_known = 0;
    s->discard_remaining = OO_SEEK_PREROLL;
    s->last_granule = -1;
    s->after_seek = 1;

    if (s->decoder) {
        (void)opus_multistream_decoder_ctl(s->decoder, OPUS_RESET_STATE);
        if (s->output_gain_q8 != 0) {
            (void)opus_multistream_decoder_ctl(s->decoder, OPUS_SET_GAIN(s->output_gain_q8));
        }
    }
    pthread_mutex_unlock(&s->mutex);
}

int64_t OOStreamLastGranule(OOStreamRef sr) {
    struct OOStream *s = (struct OOStream *)sr;
    if (!s) return -1;
    pthread_mutex_lock(&s->mutex);
    int64_t granule = s->last_granule;
    pthread_mutex_unlock(&s->mutex);
    return granule;
}

int64_t OOFindLastGranule(const uint8_t *data, size_t len) {
    if (!data || len < 14) return -1;

    size_t pos = len - 14;
    for (;;) {
        if (data[pos] == 'O' && data[pos + 1] == 'g' &&
            data[pos + 2] == 'g' && data[pos + 3] == 'S' &&
            data[pos + 4] == 0) {
            uint64_t g = 0;
            for (int b = 0; b < 8; b++) {
                g |= ((uint64_t)data[pos + 6 + (size_t)b]) << (8 * b);
            }
            if (g != UINT64_MAX && (g & ((uint64_t)1 << 63)) == 0) {
                return (int64_t)g;
            }
        }
        if (pos == 0) break;
        pos--;
    }
    return -1;
}
