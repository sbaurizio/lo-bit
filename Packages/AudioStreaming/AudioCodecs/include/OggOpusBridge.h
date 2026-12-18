// Lo-Bit addition to AudioStreaming (MIT). Ogg Opus decoding.

#ifndef OGG_OPUS_BRIDGE_H
#define OGG_OPUS_BRIDGE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef void * OOStreamRef;

typedef struct {
    int channels;          // 1...8
    int pre_skip;          // samples at 48 kHz from OpusHead
    int output_gain_q8;    // OpusHead output gain (Q7.8 dB)
    int mapping_family;    // 0 or 1 (255 is rejected)
} OOStreamInfo;

OOStreamRef OOStreamCreate(void);
void OOStreamDestroy(OOStreamRef s);
// Feed raw Ogg bytes in chunks of any size. 0 = ok, <0 = error.
int OOStreamPush(OOStreamRef s, const uint8_t *data, size_t len);
// No more bytes will come for this stream.
void OOStreamMarkEOF(OOStreamRef s);
// Bytes pushed but not yet consumed by the Ogg parser.
size_t OOStreamBufferedBytes(OOStreamRef s);
// 1 = OpusHead (and OpusTags) parsed and decoder ready (info filled); 0 = need more data;
// -1 = the stream is not Ogg Opus; -2 = unsupported (mapping family 255, bad header, decoder create failed).
int OOStreamGetInfo(OOStreamRef s, OOStreamInfo *out_info);
// Decode into interleaved float32 PCM at 48 kHz, dst has room for max_frames * channels floats.
// Returns frames written (>0), 0 = needs more data (or end of stream reached), <0 = fatal decoder error.
// Removes pre_skip at the start of the stream, applies output_gain, trims the last page to its granule
// position (end trimming on the EOS page), keeps decoded frames that do not fit for the next call.
// A corrupt packet is decoded as packet loss (opus PLC), not a fatal error.
long OOStreamReadFloat(OOStreamRef s, float *dst, int max_frames);
// The next bytes pushed come from another byte offset (seek): drop buffered bytes, queued packets and pending
// PCM, keep the header info and the decoder, reset the decoder state (OPUS_RESET_STATE), resynchronise on the
// next page with the stream's serial number, ignore pages whose serial differs, discard the first 3840
// decoded frames (80 ms pre-roll), no pre_skip.
void OOStreamResetForSeek(OOStreamRef s);
// Granule position (48 kHz samples, includes pre_skip) of the last page whose packets have been decoded,
// -1 if unknown.
int64_t OOStreamLastGranule(OOStreamRef s);
// Utility: scan a byte buffer (typically the last 64-256 KiB of a file) backwards for the last valid
// "OggS" page header and return its granule position, -1 if none.
int64_t OOFindLastGranule(const uint8_t *data, size_t len);

#ifdef __cplusplus
}
#endif

#endif // OGG_OPUS_BRIDGE_H
