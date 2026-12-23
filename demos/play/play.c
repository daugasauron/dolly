/* play FILE...: a video and music player in a window of whitney's. FFmpeg's libraries read and
 * decode; the sound is Dolly's audio and the clock: a picture is shown when the sound has come to it, and
 * passed over when it is late. A thread reads the file, so a slow one stops neither the sound that is
 * there nor the keys. */
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/avstring.h>
#include <libavutil/imgutils.h>
#include <libavutil/opt.h>
#include <libavutil/time.h>
#include <libswresample/swresample.h>
#include <libswscale/swscale.h>
#include <dolly/audio.h>
#include <math.h>
#include <poll.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <whitney.h>

#define RGB(r, g, b) (0xFF000000u | (b) << 16 | (g) << 8 | (r))
#define GROUND RGB(0x26, 0x26, 0x26)
#define TEXT RGB(0xe8, 0xe3, 0xd7)
#define FAINT RGB(0x77, 0x73, 0x6c)
#define ACCENT RGB(0xf2, 0xd4, 0x5c)
#define RATE DOLLY_AUDIO_RATE

enum {
  PICTURES = 6,             /* decoded ahead */
  SOUND_FRAMES = 4 * RATE,  /* the ring: what is decoded ahead, and what was played, for a pause */
  SOUND_AHEAD = RATE,
  QUEUED = RATE / 4,        /* given to the browser ahead */
  BLOCK = 1024,
  PACKET_BYTES = 32 << 20,  /* read ahead */
  MOST_BYTES = 256 << 20,   /* and where one of the streams has had none of it */
  MOST_PIXELS = 8192 * 4608,
  FONT = 18,                /* these three in CSS pixels */
  BAR = 44,
  BAR_MARGIN = 16,
};

/* What the reading thread has read, a queue for each stream; a seek empties them. */
typedef struct Packet {
  AVPacket *packet;
  struct Packet *next;
} Packet;
typedef struct {
  int stream;  /* -1: the file has none */
  Packet *first, *last;
  AVCodecContext *codec;
  int ended;   /* the decoder has given everything */
  int dropped; /* nothing of it is read or decoded any more */
  double next; /* the time of a frame that has none */
} Track;

static struct {
  AVFormatContext *file;
  Track video, sound;
  pthread_t reader;
  pthread_mutex_t lock;
  pthread_cond_t wake;
  size_t bytes;           /* in both queues */
  int whole, seeking, quit;
  int64_t target, least;  /* of a seek, in AV_TIME_BASE */
  int wanted, read;       /* the last seek asked for, and the one the queues are of */
  const char *failed;
} in;

static AVFrame *pictures[PICTURES];
static int picture_count, still;  /* still: a cover, one picture for the whole file */
static struct SwsContext *scaler;
static SwrContext *resampler;
static float ring[2 * SOUND_FRAMES];
static AVFrame *sound_like;       /* a frame of the kind the resampler is set for */
static int64_t decoded, given;    /* sound frames since `origin`, in the ring and to the browser */
static int sound_begun;
static int64_t silence, skip;     /* before it begins: to put in, and to leave out */
static double origin;             /* the file's time of the ring's frame 0 */
static dolly_audio audio;
static int audio_open;
static float volume = 1;
static int muted, paused, refresh;  /* refresh: the next picture is shown even while paused */
static int starting;                /* no picture or sound since the file or the seek began */
static double wall_time, wall_from;  /* the clock where there is no sound: this time at that moment */

static whitney_window *window;
static AVFrame *shown;
static int32_t image = -1, image_width, image_height;
static int dirty, seek_drag;
static double bar_until;
static char title[256];

static double seconds(void) { return av_gettime_relative() / 1e6; }

/* ---- reading ---- */

static void push(Track *track, AVPacket *packet) {
  Packet *node = malloc(sizeof *node);
  *node = (Packet){packet, NULL};
  if (track->last) track->last->next = node;
  else track->first = node;
  track->last = node;
  in.bytes += packet->size;
}

static AVPacket *pop(Track *track) {
  Packet *node = track->first;
  if (!node) return NULL;
  AVPacket *packet = node->packet;
  if (!(track->first = node->next)) track->last = NULL;
  in.bytes -= packet->size;
  free(node);
  pthread_cond_signal(&in.wake);
  return packet;
}

static void empty(Track *track) {
  for (AVPacket *packet; (packet = pop(track));) av_packet_free(&packet);
}

static int interrupted(void *unused) { return in.quit || in.seeking; }

static int waits(const Track *track) { return track->stream >= 0 && !track->dropped && !track->first; }

/* Enough is read, and no track waits; or too much. */
static int enough(void) {
  return in.bytes > MOST_BYTES || (in.bytes > PACKET_BYTES && !waits(&in.sound) && (still || !waits(&in.video)));
}

static void *read_file(void *unused) {
  pthread_mutex_lock(&in.lock);
  while (!in.quit) {
    if (in.seeking) {
      const int64_t target = in.target, least = in.least;
      const int wanted = in.wanted;
      in.seeking = 0;
      pthread_mutex_unlock(&in.lock);
      if (in.file->pb) in.file->pb->error = 0;  /* of the reading the seek broke off */
      if (avformat_seek_file(in.file, -1, least, target, INT64_MAX, 0) < 0)
        avformat_seek_file(in.file, -1, INT64_MIN, target, INT64_MAX, 0);
      pthread_mutex_lock(&in.lock);
      empty(&in.video), empty(&in.sound);
      in.whole = 0, in.read = wanted;
      continue;
    }
    if (in.whole || enough()) {
      pthread_cond_wait(&in.wake, &in.lock);
      continue;
    }
    pthread_mutex_unlock(&in.lock);
    AVPacket *packet = av_packet_alloc();
    const int error = av_read_frame(in.file, packet);
    pthread_mutex_lock(&in.lock);
    Track *track = error < 0 || in.seeking ? NULL : packet->stream_index == in.video.stream ? &in.video :
                   packet->stream_index == in.sound.stream ? &in.sound : NULL;
    if (track && !track->dropped) push(track, packet);
    else av_packet_free(&packet);
    if (error < 0 && error != AVERROR(EAGAIN) && !in.seeking) {
      in.whole = 1;
      if (error != AVERROR_EOF) in.failed = "the file could not be read to its end";
    }
  }
  pthread_mutex_unlock(&in.lock);
  return NULL;
}

/* ---- the clock ---- */

static void set_wall(double time) { wall_time = time, wall_from = seconds(); }

static int64_t queued(void) {
  dolly_audio_status status;
  return audio_open && dolly_audio_get_status(&audio, &status) == 0 ? status.queued_frames : 0;
}

/* The file's time now: of the sound heard, or where none is left, of the wall since. */
static double now(void) {
  if (paused || starting) return wall_time;
  if (in.sound.codec && (given < decoded || !in.sound.ended)) set_wall(origin + (double)(given - queued()) / RATE);
  else if (in.sound.codec) {
    const int64_t left = queued();
    if (left) set_wall(origin + (double)(given - left) / RATE);
  }
  return wall_time + seconds() - wall_from;
}

/* 0: the file does not say. */
static double length(void) { return in.file->duration <= 0 ? 0 : in.file->duration / (double)AV_TIME_BASE; }
static double first(void) { return in.file->start_time == AV_NOPTS_VALUE ? 0 : in.file->start_time / (double)AV_TIME_BASE; }

/* What the browser holds is dropped, and given again when the sound goes on. */
static void hush(void) {
  if (!audio_open) return;
  given -= queued();
  dolly_audio_close(&audio);
  audio_open = 0;
}

static void pause_or_go_on(void) {
  if (!paused) {
    wall_time = now();
    hush();
  } else wall_from = seconds();
  paused = !paused;
  dirty = 1;
}

/* ---- decoding ---- */

static double frame_time(const AVFrame *frame, const Track *track) {
  return frame->best_effort_timestamp * av_q2d(in.file->streams[track->stream]->time_base);
}

/* A frame without a time comes after the one before it. */
static void time_frame(AVFrame *frame, Track *track) {
  const double tick = av_q2d(in.file->streams[track->stream]->time_base);
  if (frame->best_effort_timestamp == AV_NOPTS_VALUE) frame->best_effort_timestamp = llrint(track->next / tick);
  const double lasts = frame->sample_rate > 0 ? (double)frame->nb_samples / frame->sample_rate : frame->duration * tick;
  track->next = frame_time(frame, track) + (lasts > 0 ? lasts : 0.04);
}

/* The stream plays no further part in this file. */
static void drop(Track *track) {
  pthread_mutex_lock(&in.lock);
  track->dropped = track->ended = 1;
  empty(track);
  pthread_mutex_unlock(&in.lock);
}

/* A decoder's next frame, or NULL: it waits for the file, or has ended. */
static AVFrame *decode(Track *track) {
  AVFrame *frame = av_frame_alloc();
  while (!track->ended && in.read == in.wanted) {
    const int status = avcodec_receive_frame(track->codec, frame);
    if (status >= 0) {
      time_frame(frame, track);
      return frame;
    }
    if (status != AVERROR(EAGAIN)) {
      track->ended = 1;
      break;
    }
    pthread_mutex_lock(&in.lock);
    const int current = in.read == in.wanted, whole = current && in.whole, starved = current && in.bytes > MOST_BYTES;
    AVPacket *packet = current ? pop(track) : NULL;
    pthread_mutex_unlock(&in.lock);
    if (!packet && !whole) {
      if (starved) drop(track);
      break;
    }
    avcodec_send_packet(track->codec, packet);  /* NULL: no more comes. A bad packet is passed over. */
    av_packet_free(&packet);
  }
  av_frame_free(&frame);
  return NULL;
}

static void begin_at(double time) {
  if (!starting) return;
  starting = 0;
  origin = time;
  set_wall(time);
}

/* The frame into the resampler, set for its kind: a stream may change it as it goes. */
static int resample(AVFrame *frame) {
  if (!sound_like || sound_like->format != frame->format || sound_like->sample_rate != frame->sample_rate ||
      av_channel_layout_compare(&sound_like->ch_layout, &frame->ch_layout)) {
    const AVChannelLayout stereo = AV_CHANNEL_LAYOUT_STEREO;
    av_frame_free(&sound_like);
    if (swr_alloc_set_opts2(&resampler, &stereo, AV_SAMPLE_FMT_FLT, RATE, &frame->ch_layout, frame->format,
                            frame->sample_rate, 0, NULL) < 0 || swr_init(resampler) < 0) return -1;
    sound_like = av_frame_clone(frame);
  }
  return swr_convert(resampler, NULL, 0, (const uint8_t **)frame->extended_data, frame->nb_samples);
}

static void unset_resampler(void) {
  av_frame_free(&sound_like);
  swr_free(&resampler);
}

/* What the resampler holds, into the ring, the silence before it first: a second's worth at most. */
static int fill_ring(void) {
  static float converted[2 * RATE];
  uint8_t *out[] = {(uint8_t *)converted};
  int count = FFMIN(silence, RATE);
  if (count) {
    memset(converted, 0, count * 2 * sizeof(float));
    silence -= count;
  } else if (sound_like) count = swr_convert(resampler, out, RATE, (const uint8_t **)sound_like->extended_data, 0);
  const int left_out = FFMIN(skip, FFMAX(count, 0));
  skip -= left_out;
  for (int i = left_out; i < count; i++, decoded++)
    memcpy(&ring[2 * (decoded % SOUND_FRAMES)], &converted[2 * i], 2 * sizeof(float));
  return count > 0;
}

/* One frame more of what is short; 0 where nothing was done. */
static int decode_ahead(void) {
  int worked = 0;
  if (in.video.codec && picture_count < (still ? 1 : PICTURES) && !(still && shown)) {
    AVFrame *frame = decode(&in.video);
    if (frame) {
      if (!still) begin_at(frame_time(frame, &in.video));
      pictures[picture_count++] = frame;
      worked = 1;
    }
  }
  /* The sound waits for the first picture: a seek comes to rest on a whole one. */
  const int wait = starting && in.video.codec && !still && !in.video.ended;
  if (in.sound.codec && !wait && decoded - given < SOUND_AHEAD && !(worked |= fill_ring())) {
    AVFrame *frame = decode(&in.sound);
    if (frame) {
      const double time = frame_time(frame, &in.sound);
      begin_at(time);
      /* The first: sound from before the first picture is left out, and silence stands where some is missing. */
      if (!sound_begun) {
        const int64_t at = llrint(av_clipd(time - origin, -3600, 3600) * RATE);
        silence = FFMAX(at, 0), skip = FFMAX(-at, 0);
        sound_begun = 1;
      }
      if (resample(frame) < 0) {
        in.failed = "its sound cannot be played";
        drop(&in.sound);
      }
      av_frame_free(&frame);
      worked = 1;
    }
  }
  if (in.video.codec && in.video.ended && !shown && !picture_count && !in.failed) in.failed = "its picture could not be decoded";
  /* Nothing more comes, and nothing has. */
  if (starting && !worked && (!in.video.codec || still || in.video.ended) && (!in.sound.codec || in.sound.ended)) {
    if (!shown && !in.failed) in.failed = "nothing in it could be decoded";
    begin_at(wall_time);
  }
  return worked;
}

static void give_sound(void) {
  if (paused || starting || !in.sound.codec) return;
  if (!audio_open && !(audio_open = dolly_audio_open(&audio) == 0)) {
    /* No sound here (another program may have it): the pictures go on by the wall. */
    drop(&in.sound);
    avcodec_free_context(&in.sound.codec);
    set_wall(wall_time);
    return;
  }
  while (queued() < QUEUED && (given + BLOCK <= decoded || (in.sound.ended && given < decoded))) {
    float block[2 * BLOCK] = {0};
    const int count = FFMIN(BLOCK, decoded - given);
    const float gain = muted ? 0 : volume;
    for (int i = 0; i < 2 * count; i++) block[i] = gain * ring[(2 * given + i) % (2 * SOUND_FRAMES)];
    if (dolly_audio_write(&audio, block, BLOCK) < 0) return;
    given += count;
  }
}

/* ---- seeking ---- */

static void drop_picture(void) {
  av_frame_free(&pictures[0]);
  memmove(pictures, pictures + 1, --picture_count * sizeof *pictures);
}

/* To the key picture before `time`, but past now when it goes forward. */
static void seek(double time) {
  const double from = now();
  time = av_clipd(time, first(), first() + (length() ? FFMAX(length() - 0.5, 0) : 1e6));
  pthread_mutex_lock(&in.lock);
  in.target = llrint(time * AV_TIME_BASE);
  in.least = time > from ? FFMIN(llrint((from + 0.1) * AV_TIME_BASE), in.target) : INT64_MIN;
  in.seeking = 1, in.wanted++;
  pthread_cond_signal(&in.wake);
  pthread_mutex_unlock(&in.lock);
  hush();
  while (picture_count) drop_picture();
  if (in.video.codec) avcodec_flush_buffers(in.video.codec);
  if (in.sound.codec) avcodec_flush_buffers(in.sound.codec);
  unset_resampler();
  in.video.ended = in.video.dropped, in.sound.ended = in.sound.dropped;
  in.video.next = in.sound.next = time;
  decoded = given = silence = skip = sound_begun = 0;
  starting = refresh = 1;
  wall_time = time;
  bar_until = seconds() + 2;
  dirty = 1;
}

/* ---- the window ---- */

static int32_t scale = 1000;  /* the screen's, in thousandths */

/* The scale until cher says it: the tab bar's file, CHER_SCALE without one. */
static void first_scale(void) {
  const char *whole = getenv("CHER_SCALE");
  FILE *file = fopen("/tmp/cher/scale", "r");
  if (whole && atoi(whole) > 0) scale = 1000 * atoi(whole);
  if (file && fscanf(file, "%d", &scale) != 1) scale = 1000;
  if (file) fclose(file);
}

/* CSS pixels as the screen's. */
static int32_t css(int32_t pixels) { return pixels * scale / 1000; }

/* The window at the size cher gives, on a screen of the scale (0 unknown). Told the scale at the size it
   opened with, it takes as many CSS pixels as that was; a size cher chose stays. */
static void resize(int32_t width, int32_t height, int32_t told) {
  static int opening = 1;
  if (told <= 0) told = scale;
  if (opening && width == whitney_width(window) && height == whitney_height(window))
    width = (int64_t)width * told / scale, height = (int64_t)height * told / scale;
  opening = 0, scale = told;
  whitney_resize(window, width, height);
}

/* A line of text, all of one size: whitney keeps the glyphs of one. */
static int32_t say(int32_t x, int32_t baseline, const char *text, uint32_t colour) {
  return whitney_text(window, x, baseline, text, colour, css(FONT));
}

static void place(int32_t *x, int32_t *y, int32_t *width, int32_t *height) {
  const int32_t across = whitney_width(window), down = whitney_height(window);
  const AVRational aspect = av_guess_sample_aspect_ratio(in.file, in.file->streams[in.video.stream], shown);
  const double shape = shown->width * (aspect.num ? av_q2d(aspect) : 1) / shown->height;
  *width = FFMAX(1, FFMIN(across, lrint(down * shape)));
  *height = FFMAX(1, FFMIN(down, lrint(*width / shape)));
  *x = (across - *width) / 2, *y = (down - *height) / 2;
}

/* The picture's pixels as whitney's image: at its size on the screen where that is smaller. */
static void convert(void) {
  int32_t x, y, width, height;
  if (!shown) return;
  place(&x, &y, &width, &height);
  if (width > shown->width || height > shown->height) width = shown->width, height = shown->height;
  if (image < 0) image = whitney_image(window, width, height);
  else if (width != image_width || height != image_height) whitney_image_resize(window, image, width, height);
  if (width != image_width || height != image_height) sws_freeContext(scaler), scaler = NULL;
  image_width = width, image_height = height;
  AVFrame *pixels = av_frame_alloc();
  pixels->format = AV_PIX_FMT_RGBA, pixels->width = width, pixels->height = height;
  if (!scaler) {
    scaler = sws_alloc_context();
    av_opt_set(scaler, "threads", "auto", 0);
    av_opt_set(scaler, "sws_flags", "fast_bilinear", 0);
  }
  if (av_frame_get_buffer(pixels, 0) >= 0 && sws_scale_frame(scaler, pixels, shown) >= 0) {
    if (pixels->linesize[0] == 4 * width) whitney_image_rows(window, image, 0, height, (uint32_t *)pixels->data[0]);
    else for (int row = 0; row < height; row++)
      whitney_image_rows(window, image, row, 1, (uint32_t *)(pixels->data[0] + (ptrdiff_t)row * pixels->linesize[0]));
  }
  av_frame_free(&pixels);
}

/* A file's words, for a line of the window or of its ctl: well-formed characters, none a control's. */
static const char *words(char line[256], const char *from) {
  const uint8_t *at = (const uint8_t *)from, *end = at + strlen(from);
  size_t length = 0;
  while (at < end && length < 250) {
    const uint8_t *start = at;
    int32_t code;
    if (av_utf8_decode(&code, &at, end, 0) < 0 || code < 0x20 || (code >= 0x7F && code < 0xA0)) line[length++] = '?';
    else for (; start < at; start++) line[length++] = *start;
  }
  line[length] = 0;
  return line;
}

static void clock_text(char *text, size_t size, double time) {
  const int whole = av_clipd(time, 0, 359999);
  if (whole >= 3600) snprintf(text, size, "%d:%02d:%02d", whole / 3600, whole / 60 % 60, whole % 60);
  else snprintf(text, size, "%d:%02d", whole / 60, whole % 60);
}

static int bar_shown(void) { return !shown || paused || still || seek_drag || seconds() < bar_until; }

static void draw(void) {
  const int32_t width = whitney_width(window), height = whitney_height(window);
  whitney_fill(window, 0, 0, width, height, shown ? RGB(0, 0, 0) : GROUND);
  if (shown) {
    int32_t x, y, across, down;
    place(&x, &y, &across, &down);
    whitney_blit(window, x, y, across, down, image, 0);
  } else {
    say(css(BAR_MARGIN), css(60), title, TEXT);
    const AVDictionaryEntry *name = av_dict_get(in.file->metadata, "title", NULL, 0);
    const AVDictionaryEntry *artist = av_dict_get(in.file->metadata, "artist", NULL, 0);
    char line[256];
    if (name) say(css(BAR_MARGIN), css(84), words(line, name->value), ACCENT);
    if (artist) say(css(BAR_MARGIN), css(108), words(line, artist->value), FAINT);
  }
  if (bar_shown()) {
    const int32_t top = height - css(BAR), left = css(BAR_MARGIN), wide = width - 2 * left;
    const double at = now() - first(), whole = length();
    char text[256], here[16], end[16];
    clock_text(here, sizeof here, at), clock_text(end, sizeof end, whole);
    whitney_fill(window, 0, top, width, css(BAR), GROUND);
    whitney_fill(window, left, top + css(6), wide, css(4), FAINT);
    if (whole > 0) whitney_fill(window, left, top + css(6), lrint(wide * av_clipd(at / whole, 0, 1)), css(4), ACCENT);
    snprintf(text, sizeof text, "%s / %s   %s%s", here, end, paused ? "paused" : "", in.failed ? in.failed : "");
    int32_t x = say(left, top + css(32), text, TEXT);
    if (muted) snprintf(text, sizeof text, "muted   ");
    else if (volume != 1) snprintf(text, sizeof text, "volume %.0f%%   ", 100 * volume);
    else text[0] = 0;
    x = say(x + css(16), top + css(32), text, TEXT);
    if (width > css(560))
      say(x + css(16), top + css(32), width > css(900) ? "space pause   h l 5 s   H L 1 min   j k volume   m mute   q quit" : "h l seek   j k volume   q quit", FAINT);
  }
  whitney_present(window, 0, 0, width, height);
  dirty = 0;
}

/* The picture whose time has come, the late ones passed over. */
static void show_picture(void) {
  const double time = now();
  int turned = 0;
  if (paused && shown && !refresh) return;
  while (picture_count > 1 && frame_time(pictures[1], &in.video) <= time) drop_picture(), turned = 1;
  if (!picture_count || (shown && !still && frame_time(pictures[0], &in.video) > time)) return;
  if (turned || !shown || shown->pts != pictures[0]->pts) {
    av_frame_free(&shown);
    shown = av_frame_clone(pictures[0]);
    convert();
    dirty = 1;
  }
  refresh = 0;
  /* Far behind, the decoder leaves out what no other picture needs. */
  if (!still) in.video.codec->skip_frame = time - frame_time(shown, &in.video) > 0.5 ? AVDISCARD_NONREF : AVDISCARD_DEFAULT;
  if (picture_count > 1 || in.video.ended) drop_picture();
}

/* Until a picture is decoded, or the file has kept the keys waiting long enough. */
static void next_picture(void) {
  const double until = seconds() + 2;
  while (!picture_count && !in.video.ended && seconds() < until) if (!decode_ahead()) av_usleep(1000);
}

/* The next picture, alone: paused. */
static void step(void) {
  if (!in.video.codec || still) return;
  if (!paused) pause_or_go_on();
  next_picture();
  if (picture_count && shown && frame_time(pictures[0], &in.video) <= frame_time(shown, &in.video)) drop_picture();
  next_picture();
  if (!picture_count) return;
  av_frame_free(&shown);
  shown = pictures[0];
  memmove(pictures, pictures + 1, --picture_count * sizeof *pictures);
  wall_time = frame_time(shown, &in.video);
  /* The sound goes on from this picture, where the ring still has it. */
  given = av_clip64(llround((wall_time - origin) * RATE), FFMAX(0, decoded - SOUND_FRAMES), decoded);
  convert();
  dirty = 1;
}

/* All of the file has been seen and heard. */
static int at_end(void) {
  return (in.video.codec || in.sound.codec) && !starting && !picture_count && (!in.video.codec || still || in.video.ended) &&
    (!in.sound.codec || (in.sound.ended && given == decoded && !queued()));
}

/* 0: go on; 1 to the next file, -1 to the one before, 2 to quit. */
static int key(const char *name, size_t size, int control) {
  char k[16] = "";
  memcpy(k, name, FFMIN(size, sizeof k - 1));
  if (control) return !strcmp(k, "c") || !strcmp(k, "q") ? 2 : 0;
  bar_until = seconds() + 2, dirty = 1;
  if (!strcmp(k, "q")) return 2;
  if (!strcmp(k, "n")) return 1;
  if (!strcmp(k, "p")) return -1;
  if (!strcmp(k, " ")) {
    if (at_end()) seek(first());
    pause_or_go_on();
  }
  else if (!strcmp(k, "l") || !strcmp(k, "ArrowRight")) seek(now() + 5);
  else if (!strcmp(k, "h") || !strcmp(k, "ArrowLeft")) seek(now() - 5);
  else if (!strcmp(k, "L")) seek(now() + 60);
  else if (!strcmp(k, "H")) seek(now() - 60);
  else if (!strcmp(k, "k") || !strcmp(k, "ArrowUp")) volume = FFMIN(volume + 0.1f, 1);
  else if (!strcmp(k, "j") || !strcmp(k, "ArrowDown")) volume = FFMAX(volume - 0.1f, 0);
  else if (!strcmp(k, "m")) muted = !muted;
  else if (!strcmp(k, ".")) step();
  else if (k[0] >= '0' && k[0] <= '9' && !k[1]) seek(first() + length() * (k[0] - '0') / 10);
  return 0;
}

static void pointer(const whitney_record *r) {
  const int32_t top = whitney_height(window) - css(BAR), left = css(BAR_MARGIN), wide = whitney_width(window) - 2 * left;
  if (!bar_shown()) dirty = 1;
  bar_until = seconds() + 2;
  if (r->action == DOLLY_ARETHA_PRESS && r->y < top) pause_or_go_on();
  else if (r->action == DOLLY_ARETHA_PRESS) seek_drag = 1;
  if (seek_drag && (r->action == DOLLY_ARETHA_PRESS || r->action == DOLLY_ARETHA_RELEASE))
    seek(first() + length() * av_clipd((r->x - left) / (double)wide, 0, 1));
  if (r->action == DOLLY_ARETHA_RELEASE) seek_drag = 0;
}

/* ---- a file ---- */

static AVCodecContext *open_track(enum AVMediaType type, Track *track) {
  const AVCodec *codec;
  *track = (Track){.stream = -1};
  track->stream = av_find_best_stream(in.file, type, -1, -1, &codec, 0);
  if (track->stream == AVERROR_DECODER_NOT_FOUND) in.failed = type == AVMEDIA_TYPE_VIDEO ? "its picture cannot be decoded here" : "its sound cannot be decoded here";
  if (track->stream < 0) return NULL;
  AVCodecContext *context = avcodec_alloc_context3(codec);
  avcodec_parameters_to_context(context, in.file->streams[track->stream]->codecpar);
  context->pkt_timebase = in.file->streams[track->stream]->time_base;
  context->thread_count = 4;
  context->max_pixels = MOST_PIXELS;
  if (avcodec_open2(context, codec, NULL) < 0) {
    avcodec_free_context(&context);
    track->stream = -1;
  }
  return track->codec = context;
}

/* NULL, or why the file does not play. */
static const char *open_file(const char *path) {
  static char why[AV_ERROR_MAX_STRING_SIZE];
  in.quit = in.seeking = 0;
  in.file = avformat_alloc_context();
  in.file->interrupt_callback.callback = interrupted;
  int error = avformat_open_input(&in.file, path, NULL, NULL);
  if (error >= 0) error = avformat_find_stream_info(in.file, NULL);
  if (error < 0) {
    avformat_close_input(&in.file);
    av_strerror(error, why, sizeof why);
    return why;
  }
  in.failed = NULL;
  open_track(AVMEDIA_TYPE_VIDEO, &in.video);
  open_track(AVMEDIA_TYPE_AUDIO, &in.sound);
  if (!in.video.codec && !in.sound.codec) {
    avformat_close_input(&in.file);
    return "it has no picture or sound this player can decode";
  }
  still = in.video.codec && (in.file->streams[in.video.stream]->disposition & AV_DISPOSITION_ATTACHED_PIC);
  words(title, strrchr(path, '/') ? strrchr(path, '/') + 1 : path);
  in.bytes = 0, in.whole = in.wanted = in.read = 0;
  decoded = given = silence = skip = sound_begun = 0, paused = refresh = seek_drag = 0, starting = 1;
  wall_time = first();
  bar_until = seconds() + 2, dirty = 1;
  pthread_create(&in.reader, NULL, read_file, NULL);
  return NULL;
}

static void close_file(void) {
  pthread_mutex_lock(&in.lock);
  in.quit = 1;
  pthread_cond_signal(&in.wake);
  pthread_mutex_unlock(&in.lock);
  pthread_join(in.reader, NULL);
  hush();
  while (picture_count) drop_picture();
  av_frame_free(&shown);
  empty(&in.video), empty(&in.sound);
  avcodec_free_context(&in.video.codec), avcodec_free_context(&in.sound.codec);
  unset_resampler(), sws_freeContext(scaler), scaler = NULL;
  avformat_close_input(&in.file);
}

/* Plays the file: 1 to the next, -1 to the one before, 2 to quit. */
static int play(int last) {
  double drawn = 0;
  for (;;) {
    int worked = decode_ahead();
    give_sound();
    show_picture();
    if (at_end() && !paused) {
      if (!last) return 1;
      paused = 1, dirty = 1;
    }
    const double time = seconds();
    static int bar_before;
    if (bar_shown() != bar_before) bar_before = !bar_before, dirty = 1;
    if (dirty || (bar_before && !paused && time - drawn > 0.25)) draw(), drawn = time;
    struct pollfd ready = {whitney_fd(window), POLLIN, 0};
    poll(&ready, 1, worked ? 0 : paused && !starting ? 100 : 4);
    whitney_record records[32];
    const int32_t count = whitney_read(window, records, 32);
    if (count < 0) return 2;
    for (int32_t i = 0; i < count; i++) {
      const whitney_record *r = &records[i];
      if (r->type == DOLLY_ARETHA_CLOSE) return 2;
      if (r->type == DOLLY_ARETHA_KEY && r->action != DOLLY_ARETHA_RELEASE && !(r->modifiers & (DOLLY_ARETHA_ALT | DOLLY_ARETHA_META))) {
        const int next = key((const char *)r->data, r->key_length, r->modifiers & DOLLY_ARETHA_CONTROL);
        if (next) return next;
      }
      if (r->type == DOLLY_ARETHA_POINTER && (r->flags & DOLLY_ARETHA_PRIMARY)) pointer(r);
      if (r->type == DOLLY_ARETHA_RESIZE && r->x > 0 && r->y > 0) {
        resize(r->x, r->y, r->a);
        convert();
        dirty = 1;
      }
    }
  }
}

int main(int count, char **paths) {
  if (count < 2) return fprintf(stderr, "usage: play FILE...\n"), 2;
  av_log_set_level(AV_LOG_FATAL);  /* a line for each bad picture otherwise */
  pthread_mutex_init(&in.lock, NULL), pthread_cond_init(&in.wake, NULL);
  first_scale();
  int failed = 0;
  for (int at = 1; at < count;) {
    const char *why = open_file(paths[at]);
    if (why) {
      fprintf(stderr, "play: %s: %s\n", paths[at], why);
      failed = 1, at++;
      continue;
    }
    if (!window) {
      const AVCodecParameters *video = in.video.codec && !still ? in.file->streams[in.video.stream]->codecpar : NULL;
      window = whitney_open("play", css(video ? av_clip(video->width, 320, 1280) : 640), css(video ? av_clip(video->height, 180, 720) : 200));
      if (!window) return fprintf(stderr, "play: no window\n"), 1;
    }
    char line[300];
    snprintf(line, sizeof line, "title %s", title);
    whitney_command(window, line);
    const int next = play(at == count - 1);
    if (in.failed) fprintf(stderr, "play: %s: %s\n", paths[at], in.failed), failed = 1;
    close_file();
    if (next == 2) break;
    at = FFMAX(1, at + next);
  }
  if (window) whitney_close(window);
  return failed;
}
