#define CURL_DISABLE_TYPECHECK
#include <curl/curl.h>

#include <ctype.h>
#include <errno.h>
#include <limits.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <time.h>
#include <unistd.h>

#include <dolly/http.h>

#define DOLLY_EASY_MAGIC 0x4355524cu
#define DOLLY_MULTI_MAGIC 0x4d554c54u
enum { PROTOCOL_HTTP = 1, PROTOCOL_HTTPS = 2, PROTOCOL_ALL = 3 };

typedef struct {
  uint32_t magic;
  char *url;
  char *custom_method;
  char *range;
  char *username;
  char *password;
  char *userpwd;
  unsigned protocols;
  long http_auth;
  long timeout_milliseconds;
  struct curl_slist *headers;
  const void *post_fields;
  curl_off_t post_size;
  curl_off_t input_size;
  long follow;
  long fail_on_error;
  long nobody;
  long post;
  long upload;
  long verbose;
  long progress;
  void *private_data;
  curl_write_callback write_function;
  void *write_data;
  curl_write_callback header_function;
  void *header_data;
  curl_read_callback read_function;
  void *read_data;
  curl_debug_callback debug_function;
  void *debug_data;
  curl_progress_callback progress_function;
  void *progress_data;
  char *error_buffer;
  double received;
  long response_code;
  long connect_code;
  long auth_available;
  curl_off_t retry_after;
  char *effective_url;
  char *content_type;
} DollyEasy;

typedef struct {
  const char *method;
  char *headers;
  unsigned char *body;
  size_t body_size;
  unsigned int sequence;
  int prepared;
  int progressed;
  double deadline;
  dolly_http_response response;
  size_t url_length, url_capacity;
} DollyTransfer;

typedef struct DollyMultiEntry {
  DollyEasy *easy;
  DollyTransfer transfer;
  CURLcode result;
  int complete;
  int reported;
  struct DollyMultiEntry *next;
} DollyMultiEntry;

typedef struct {
  uint32_t magic;
  DollyMultiEntry *entries;
  CURLMsg message;
} DollyMulti;

typedef struct {
  DollyEasy *easy;
  dolly_http_response *response;
} CallbackContext;

static int valid_easy(const DollyEasy *easy) {
  return easy != NULL && easy->magic == DOLLY_EASY_MAGIC;
}

static int valid_multi(const DollyMulti *multi) {
  return multi != NULL && multi->magic == DOLLY_MULTI_MAGIC;
}

static int replace_string(char **target, const char *value) {
  char *copy = value == NULL ? NULL : strdup(value);
  if (value != NULL && copy == NULL) return 0;
  free(*target);
  *target = copy;
  return 1;
}

static void reset_result(DollyEasy *easy) {
  easy->received = 0;
  easy->response_code = 0;
  easy->connect_code = 0;
  easy->auth_available = 0;
  easy->retry_after = 0;
  free(easy->effective_url);
  easy->effective_url = NULL;
  free(easy->content_type);
  easy->content_type = NULL;
  if (easy->error_buffer != NULL) easy->error_buffer[0] = '\0';
}

static const DollyEasy easy_defaults = {
    .magic = DOLLY_EASY_MAGIC, .post_size = -1, .input_size = -1,
    .protocols = PROTOCOL_ALL, .http_auth = CURLAUTH_BASIC,
};

static void free_strings(DollyEasy *easy) {
  free(easy->url);
  free(easy->custom_method);
  free(easy->range);
  free(easy->username);
  free(easy->password);
  free(easy->userpwd);
  free(easy->effective_url);
  free(easy->content_type);
}

static size_t default_write(char *bytes, size_t size, size_t count,
                            void *stream) {
  FILE *file = stream == NULL ? stdout : stream;
  return fwrite(bytes, size, count, file);
}

static size_t perform_write(const void *bytes, size_t length, void *context) {
  CallbackContext *callback = context;
  DollyEasy *easy = callback->easy;
  if (easy->fail_on_error && callback->response->status >= 400) return length;
  if (easy->debug_function != NULL && easy->verbose) {
    easy->debug_function((CURL *)easy, CURLINFO_DATA_IN, (char *)bytes,
                         length, easy->debug_data);
  }
  curl_write_callback write = easy->write_function == NULL
                                   ? default_write
                                   : easy->write_function;
  return write((char *)bytes, 1, length, easy->write_data);
}

static void capture_header(DollyEasy *easy, const char *bytes, size_t length) {
  static const char content_type[] = "content-type:";
  static const char retry_after[] = "retry-after:";
  if (length > sizeof(content_type) - 1 &&
      strncasecmp(bytes, content_type, sizeof(content_type) - 1) == 0) {
    const char *value = bytes + sizeof(content_type) - 1;
    const char *end = bytes + length;
    while (value < end && isspace((unsigned char)*value)) value++;
    while (end > value && isspace((unsigned char)end[-1])) end--;
    char *copy = strndup(value, (size_t)(end - value));
    if (copy != NULL) {
      free(easy->content_type);
      easy->content_type = copy;
    }
  } else if (length > sizeof(retry_after) - 1 &&
             strncasecmp(bytes, retry_after, sizeof(retry_after) - 1) == 0) {
    const char *value = bytes + sizeof(retry_after) - 1;
    while ((size_t)(value - bytes) < length &&
           isspace((unsigned char)*value)) value++;
    char *end = NULL;
    long long parsed = strtoll(value, &end, 10);
    if (end != value && parsed >= 0) easy->retry_after = parsed;
  }
}

static size_t perform_header(const void *bytes, size_t length, void *context) {
  CallbackContext *callback = context;
  DollyEasy *easy = callback->easy;
  capture_header(easy, bytes, length);
  if (easy->debug_function != NULL && easy->verbose) {
    easy->debug_function((CURL *)easy, CURLINFO_HEADER_IN, (char *)bytes,
                         length, easy->debug_data);
  }
  if (easy->header_function == NULL) return length;
  return easy->header_function((char *)bytes, 1, length, easy->header_data);
}

static int append_bytes(char **buffer, size_t *length, size_t *capacity,
                        const void *bytes, size_t count) {
  if (count > SIZE_MAX - *length - 1) return 0;
  size_t needed = *length + count + 1;
  if (needed > *capacity) {
    size_t grown = *capacity == 0 ? 256 : *capacity;
    while (grown < needed) {
      if (grown > SIZE_MAX / 2) {
        grown = needed;
        break;
      }
      grown *= 2;
    }
    char *next = realloc(*buffer, grown);
    if (next == NULL) return 0;
    *buffer = next;
    *capacity = grown;
  }
  memcpy(*buffer + *length, bytes, count);
  *length += count;
  (*buffer)[*length] = '\0';
  return 1;
}

static int append_header(char **buffer, size_t *length, size_t *capacity,
                         const char *line) {
  if (line == NULL || line[0] == '\0') return 1;
  const char *colon = strchr(line, ':');
  if (colon == NULL) return 1;
  size_t name_length = (size_t)(colon - line);
  if ((name_length == 14 && strncasecmp(line, "content-length", 14) == 0) ||
      (name_length == 17 && strncasecmp(line, "transfer-encoding", 17) == 0) ||
      (name_length == 4 && strncasecmp(line, "host", 4) == 0)) {
    return 1;
  }
  return append_bytes(buffer, length, capacity, line, strlen(line)) &&
         append_bytes(buffer, length, capacity, "\r\n", 2);
}

static char *basic_authorization(const DollyEasy *easy) {
  if (easy->http_auth != CURLAUTH_BASIC) return NULL;
  const char *username = easy->username;
  const char *password = easy->password;
  const char *combined = easy->userpwd;
  char *temporary = NULL;
  if (combined == NULL && username != NULL) {
    size_t user_length = strlen(username);
    size_t password_length = password == NULL ? 0 : strlen(password);
    temporary = malloc(user_length + password_length + 2);
    if (temporary == NULL) return NULL;
    memcpy(temporary, username, user_length);
    temporary[user_length] = ':';
    if (password_length != 0) {
      memcpy(temporary + user_length + 1, password, password_length);
    }
    temporary[user_length + password_length + 1] = '\0';
    combined = temporary;
  }
  if (combined == NULL) return NULL;

  static const char alphabet[] =
      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  size_t input_length = strlen(combined);
  size_t encoded_length = 4 * ((input_length + 2) / 3);
  char *header = malloc(sizeof("Authorization: Basic ") + encoded_length);
  if (header == NULL) {
    free(temporary);
    return NULL;
  }
  memcpy(header, "Authorization: Basic ", sizeof("Authorization: Basic ") - 1);
  char *output = header + sizeof("Authorization: Basic ") - 1;
  for (size_t offset = 0, encoded = 0; offset < input_length; offset += 3) {
    uint32_t value = (uint32_t)(unsigned char)combined[offset] << 16;
    if (offset + 1 < input_length)
      value |= (uint32_t)(unsigned char)combined[offset + 1] << 8;
    if (offset + 2 < input_length)
      value |= (unsigned char)combined[offset + 2];
    output[encoded++] = alphabet[(value >> 18) & 63];
    output[encoded++] = alphabet[(value >> 12) & 63];
    output[encoded++] = offset + 1 < input_length ? alphabet[(value >> 6) & 63] : '=';
    output[encoded++] = offset + 2 < input_length ? alphabet[value & 63] : '=';
  }
  output[encoded_length] = '\0';
  free(temporary);
  return header;
}

static CURLcode collect_upload(DollyEasy *easy, unsigned char **body,
                               size_t *body_size) {
  if (!easy->post && !easy->upload) return CURLE_OK;
  if (!easy->upload && easy->post_fields != NULL) {
    size_t length = easy->post_size < 0
                        ? strlen((const char *)easy->post_fields)
                        : (size_t)easy->post_size;
    if ((curl_off_t)length != easy->post_size && easy->post_size >= 0)
      return CURLE_OUT_OF_MEMORY;
    *body = malloc(length == 0 ? 1 : length);
    if (*body == NULL) return CURLE_OUT_OF_MEMORY;
    memcpy(*body, easy->post_fields, length);
    *body_size = length;
    return CURLE_OK;
  }
  const curl_off_t expected_size = easy->upload ? easy->input_size : easy->post_size;
  if (expected_size == 0) return CURLE_OK;

  curl_read_callback read_callback = easy->read_function;
  void *read_data = easy->read_data;
  size_t capacity = expected_size > 0 &&
                            (uint64_t)expected_size <= SIZE_MAX
                        ? (size_t)expected_size
                        : 65536;
  if (capacity == 0) capacity = 1;
  unsigned char *result = malloc(capacity);
  if (result == NULL) return CURLE_OUT_OF_MEMORY;
  size_t length = 0;
  for (;;) {
    if (length == capacity) {
      if (capacity > SIZE_MAX / 2) {
        free(result);
        return CURLE_OUT_OF_MEMORY;
      }
      capacity *= 2;
      unsigned char *grown = realloc(result, capacity);
      if (grown == NULL) {
        free(result);
        return CURLE_OUT_OF_MEMORY;
      }
      result = grown;
    }
    size_t count = read_callback == NULL
                       ? fread(result + length, 1, capacity - length,
                               read_data == NULL ? stdin : read_data)
                       : read_callback((char *)result + length, 1,
                                       capacity - length, read_data);
    if (count == CURL_READFUNC_ABORT || count == CURL_READFUNC_PAUSE ||
        count > capacity - length) {
      free(result);
      return count == CURL_READFUNC_ABORT ? CURLE_ABORTED_BY_CALLBACK : CURLE_READ_ERROR;
    }
    if (count == 0) {
      if ((expected_size >= 0 && (curl_off_t)length != expected_size) ||
          (read_callback == NULL && ferror(read_data == NULL ? stdin : read_data))) {
        free(result);
        return CURLE_READ_ERROR;
      }
      break;
    }
    length += count;
    if (expected_size >= 0 && (curl_off_t)length >= expected_size) break;
  }
  *body = result;
  *body_size = length;
  return CURLE_OK;
}

static double monotonic_milliseconds(void) {
  struct timespec now;
  clock_gettime(CLOCK_MONOTONIC, &now);
  return (double)now.tv_sec * 1e3 + (double)now.tv_nsec / 1e6;
}

/* Percent-decodes [text, end) into a new string. */
static char *decoded_copy(const char *text, const char *end) {
  char *copy = malloc((size_t)(end - text) + 1);
  size_t length = 0;
  for (; copy != NULL && text < end; text++) {
    unsigned byte;
    if (*text == '%' && end - text > 2 && isxdigit((unsigned char)text[1]) &&
        isxdigit((unsigned char)text[2]) && sscanf(text + 1, "%2x", &byte) == 1) {
      copy[length++] = (char)byte;
      text += 2;
    } else copy[length++] = *text;
  }
  if (copy != NULL) copy[length] = '\0';
  return copy;
}

/* scheme://user:password@host: Fetch refuses credentials in a URL, so they
 * become the user name and password, which later options may replace. */
static int set_url(DollyEasy *easy, const char *url) {
  const char *authority = url == NULL ? NULL : strstr(url, "://");
  const char *at = NULL;
  if (authority != NULL) {
    authority += 3;
    for (const char *byte = authority; *byte != '\0' && strchr("/?#", *byte) == NULL; byte++)
      if (*byte == '@') at = byte;
  }
  if (at == NULL) return replace_string(&easy->url, url);
  const char *colon = memchr(authority, ':', (size_t)(at - authority));
  char *stripped = malloc(strlen(url) + 1);
  char *username = decoded_copy(authority, colon != NULL ? colon : at);
  char *password = colon == NULL ? NULL : decoded_copy(colon + 1, at);
  if (stripped == NULL || username == NULL || (colon != NULL && password == NULL)) {
    free(stripped); free(username); free(password);
    return 0;
  }
  sprintf(stripped, "%.*s%s", (int)(authority - url), url, at + 1);
  free(easy->url); free(easy->username); free(easy->password);
  easy->url = stripped;
  easy->username = username;
  easy->password = password;
  return 1;
}

static CURLcode map_http_error(int error) {
  if (error == -ENOMEM || error == -EOVERFLOW) return CURLE_OUT_OF_MEMORY;
  if (error == -EPROTONOSUPPORT) return CURLE_UNSUPPORTED_PROTOCOL;
  if (error == -EACCES) return CURLE_REMOTE_ACCESS_DENIED;
  if (error == -EDQUOT) return CURLE_TOO_LARGE;
  if (error == -E2BIG) return CURLE_FILESIZE_EXCEEDED;
  if (error == -ETIMEDOUT) return CURLE_OPERATION_TIMEDOUT;
  if (error == -ECANCELED) return CURLE_WRITE_ERROR;
  if (error == -EINVAL) return CURLE_BAD_FUNCTION_ARGUMENT;
  return CURLE_COULDNT_CONNECT;
}

CURLcode curl_global_init(long flags) {
  (void)flags;
  return CURLE_OK;
}

void curl_global_cleanup(void) {}

CURLcode curl_global_trace(const char *config) {
  return config == NULL || config[0] == '\0' ? CURLE_OK : CURLE_NOT_BUILT_IN;
}

CURLsslset curl_global_sslset(curl_sslbackend id, const char *name,
                              const curl_ssl_backend ***available) {
  (void)id;
  (void)name;
  if (available != NULL) *available = NULL;
  return CURLSSLSET_NO_BACKENDS;
}

CURL *curl_easy_init(void) {
  DollyEasy *easy = malloc(sizeof(*easy));
  if (easy != NULL) *easy = easy_defaults;
  return (CURL *)easy;
}

void curl_easy_reset(CURL *handle) {
  DollyEasy *easy = (DollyEasy *)handle;
  if (!valid_easy(easy)) return;
  free_strings(easy);
  *easy = easy_defaults;
}

void curl_easy_cleanup(CURL *handle) {
  DollyEasy *easy = (DollyEasy *)handle;
  if (!valid_easy(easy)) return;
  free_strings(easy);
  easy->magic = 0;
  free(easy);
}

/* curl_formadd is not provided, so there is never a form to free; the Rust
 * curl crate links this for the form its handles may own. */
void curl_formfree(struct curl_httppost *form) { (void)form; }

CURL *curl_easy_duphandle(CURL *handle) {
  DollyEasy *source = (DollyEasy *)handle;
  if (!valid_easy(source)) return NULL;
  DollyEasy *copy = curl_easy_init();
  if (copy == NULL) return NULL;
  uint32_t magic = copy->magic;
  *copy = *source;
  copy->magic = magic;
  copy->url = NULL;
  copy->custom_method = NULL;
  copy->range = NULL;
  copy->username = NULL;
  copy->password = NULL;
  copy->userpwd = NULL;
  copy->effective_url = NULL;
  copy->content_type = NULL;
  if (!replace_string(&copy->url, source->url) ||
      !replace_string(&copy->custom_method, source->custom_method) ||
      !replace_string(&copy->range, source->range) ||
      !replace_string(&copy->username, source->username) ||
      !replace_string(&copy->password, source->password) ||
      !replace_string(&copy->userpwd, source->userpwd)) {
    curl_easy_cleanup(copy);
    return NULL;
  }
  reset_result(copy);
  return (CURL *)copy;
}

static CURLcode set_transfer_size(curl_off_t *target, curl_off_t value) {
  if (value < -1) return CURLE_BAD_FUNCTION_ARGUMENT;
  *target = value;
  return CURLE_OK;
}

static CURLcode set_protocols(DollyEasy *easy, const char *names) {
  if (names == NULL || strcasecmp(names, "all") == 0) {
    easy->protocols = PROTOCOL_ALL;
    return CURLE_OK;
  }
  unsigned protocols = 0;
  const char *cursor = names;
  do {
    const char *comma = strchr(cursor, ',');
    const size_t length = comma == NULL ? strlen(cursor) : (size_t)(comma - cursor);
    if (length == 4 && strncasecmp(cursor, "http", length) == 0) protocols |= PROTOCOL_HTTP;
    else if (length == 5 && strncasecmp(cursor, "https", length) == 0) protocols |= PROTOCOL_HTTPS;
    else if (length != 0) return CURLE_UNSUPPORTED_PROTOCOL;
    if (comma == NULL) break;
    cursor = comma + 1;
  } while (1);
  if (protocols == 0) return CURLE_BAD_FUNCTION_ARGUMENT;
  easy->protocols = protocols;
  return CURLE_OK;
}

CURLcode curl_easy_setopt(CURL *handle, CURLoption option, ...) {
  DollyEasy *easy = (DollyEasy *)handle;
  if (!valid_easy(easy)) return CURLE_BAD_FUNCTION_ARGUMENT;
  va_list arguments;
  va_start(arguments, option);
  CURLcode result = CURLE_OK;
#define STRING_OPTION(field) \
  do { if (!replace_string(&easy->field, va_arg(arguments, const char *))) \
         result = CURLE_OUT_OF_MEMORY; } while (0)
  switch (option) {
    case CURLOPT_URL:
      if (!set_url(easy, va_arg(arguments, const char *))) result = CURLE_OUT_OF_MEMORY;
      break;
    case CURLOPT_CUSTOMREQUEST: STRING_OPTION(custom_method); break;
    case CURLOPT_RANGE: STRING_OPTION(range); break;
    case CURLOPT_USERNAME: STRING_OPTION(username); break;
    case CURLOPT_PASSWORD: STRING_OPTION(password); break;
    case CURLOPT_USERPWD: STRING_OPTION(userpwd); break;
    case CURLOPT_PROTOCOLS_STR: result = set_protocols(easy, va_arg(arguments, const char *)); break;
    case CURLOPT_WRITEDATA: easy->write_data = va_arg(arguments, void *); break;
    case CURLOPT_HEADERDATA: easy->header_data = va_arg(arguments, void *); break;
    case CURLOPT_READDATA: easy->read_data = va_arg(arguments, void *); break;
    case CURLOPT_DEBUGDATA: easy->debug_data = va_arg(arguments, void *); break;
    case CURLOPT_PROGRESSDATA: easy->progress_data = va_arg(arguments, void *); break;
    case CURLOPT_PRIVATE: easy->private_data = va_arg(arguments, void *); break;
    case CURLOPT_ERRORBUFFER: easy->error_buffer = va_arg(arguments, char *); break;
    case CURLOPT_POSTFIELDS: easy->post_fields = va_arg(arguments, const void *); easy->post = 1; easy->upload = 0; break;
    case CURLOPT_HTTPHEADER: easy->headers = va_arg(arguments, struct curl_slist *); break;
    case CURLOPT_WRITEFUNCTION: easy->write_function = va_arg(arguments, curl_write_callback); break;
    case CURLOPT_HEADERFUNCTION: easy->header_function = va_arg(arguments, curl_write_callback); break;
    case CURLOPT_READFUNCTION: easy->read_function = va_arg(arguments, curl_read_callback); break;
    case CURLOPT_DEBUGFUNCTION: easy->debug_function = va_arg(arguments, curl_debug_callback); break;
    case CURLOPT_PROGRESSFUNCTION: easy->progress_function = va_arg(arguments, curl_progress_callback); break;
    case CURLOPT_NOPROGRESS: easy->progress = !va_arg(arguments, long); break;
    case CURLOPT_POSTFIELDSIZE: result = set_transfer_size(&easy->post_size, va_arg(arguments, long)); break;
    case CURLOPT_POSTFIELDSIZE_LARGE: result = set_transfer_size(&easy->post_size, va_arg(arguments, curl_off_t)); break;
    case CURLOPT_INFILESIZE_LARGE: result = set_transfer_size(&easy->input_size, va_arg(arguments, curl_off_t)); break;
    case CURLOPT_FOLLOWLOCATION: {
      const long value = va_arg(arguments, long);
      if (value == 0 || value == 1) easy->follow = value;
      else result = CURLE_NOT_BUILT_IN;
      break;
    }
    case CURLOPT_FAILONERROR: easy->fail_on_error = va_arg(arguments, long); break;
    case CURLOPT_NOBODY: easy->nobody = va_arg(arguments, long); break;
    case CURLOPT_POST: easy->post = va_arg(arguments, long); if (easy->post) easy->upload = 0; break;
    case CURLOPT_UPLOAD: easy->upload = va_arg(arguments, long); if (easy->upload) easy->post = 0; break;
    case CURLOPT_HTTPGET:
      if (va_arg(arguments, long)) { easy->post = 0; easy->upload = 0; easy->nobody = 0; }
      break;
    case CURLOPT_VERBOSE: easy->verbose = va_arg(arguments, long); break;
    /* A deadline for the whole transfer, kept here: it cancels the request. */
    case CURLOPT_TIMEOUT:
    case CURLOPT_TIMEOUT_MS: {
      const long value = va_arg(arguments, long);
      if (value < 0 || value > LONG_MAX / 1000) result = CURLE_BAD_FUNCTION_ARGUMENT;
      else easy->timeout_milliseconds = option == CURLOPT_TIMEOUT ? value * 1000 : value;
      break;
    }

    case CURLOPT_SSL_VERIFYPEER: {
      /* Browser TLS verification is mandatory, never relaxed by userspace. */
      if (va_arg(arguments, long) != 1) result = CURLE_NOT_BUILT_IN;
      break;
    }
    case CURLOPT_SSL_VERIFYHOST: {
      const long value = va_arg(arguments, long);
      if (value != 1 && value != 2) result = CURLE_NOT_BUILT_IN;
      break;
    }
    case CURLOPT_HTTPAUTH: {
      const long value = va_arg(arguments, long);
      if (value == CURLAUTH_NONE || value == CURLAUTH_BASIC) easy->http_auth = value;
      else result = CURLE_NOT_BUILT_IN;
      break;
    }
    case CURLOPT_USERAGENT:
    case CURLOPT_ACCEPT_ENCODING:
      /* Request metadata, not authority over browser-owned wire headers: the
       * broker strips both, which also avoids engine-specific CORS preflights. */
      (void)va_arg(arguments, const char *);
      break;
    case CURLOPT_HTTP_VERSION: {
      /* The browser negotiates the version. A preference libcurl itself may
       * fall back from is accepted; a version to enforce is refused. */
      const long value = va_arg(arguments, long);
      if (value != CURL_HTTP_VERSION_NONE && value != CURL_HTTP_VERSION_2_0 &&
          value != CURL_HTTP_VERSION_2TLS && value != CURL_HTTP_VERSION_3)
        result = CURLE_NOT_BUILT_IN;
      break;
    }
    case CURLOPT_PIPEWAIT:
      /* A hint to wait for a connection that multiplexes rather than open
       * another. It changes no response; the browser pools connections. */
      break;
    case CURLOPT_SEEKFUNCTION:
    case CURLOPT_SEEKDATA:
      /* libcurl seeks only to send a body again. Here the body is read once,
       * whole, before the request starts, and the browser resends it. */
      break;
    case CURLOPT_OPENSOCKETFUNCTION:
    case CURLOPT_OPENSOCKETDATA:
      /* libcurl calls it to open a connection, which it never does here: the
       * browser owns every connection. */
      break;

    /* These controls need facilities this adapter does not implement. Do not
     * acknowledge them merely because upstream headers define the options. */
    case CURLOPT_REDIR_PROTOCOLS_STR:
    case CURLOPT_PINNEDPUBLICKEY:
    case CURLOPT_CONNECTTIMEOUT:
    case CURLOPT_CONNECTTIMEOUT_MS:
    case CURLOPT_NETRC:
    case CURLOPT_PROXYAUTH:
    case CURLOPT_LOW_SPEED_LIMIT:
    case CURLOPT_LOW_SPEED_TIME:
    case CURLOPT_MAXREDIRS:
    case CURLOPT_POSTREDIR:
    case CURLOPT_IPRESOLVE:
    case CURLOPT_FTP_USE_EPSV:
    case CURLOPT_USE_SSL:
    case CURLOPT_TCP_KEEPALIVE:
    case CURLOPT_TCP_KEEPIDLE:
    case CURLOPT_TCP_KEEPINTVL:
    case CURLOPT_TCP_KEEPCNT:
    case CURLOPT_SSLVERSION:
    case CURLOPT_SSL_OPTIONS:
    case CURLOPT_PORT:
    case CURLOPT_PROXY:
    case CURLOPT_NOPROXY:
    case CURLOPT_PROXYUSERNAME:
    case CURLOPT_PROXYPASSWORD:
    case CURLOPT_PROXY_CAINFO:
    case CURLOPT_PROXY_SSLCERT:
    case CURLOPT_PROXY_SSLKEY:
    case CURLOPT_PROXY_KEYPASSWD:
    case CURLOPT_SSLCERT:
    case CURLOPT_SSLCERTTYPE:
    case CURLOPT_SSLKEY:
    case CURLOPT_SSLKEYTYPE:
    case CURLOPT_KEYPASSWD:
    case CURLOPT_CAPATH:
    case CURLOPT_CAINFO:
    case CURLOPT_SSL_CIPHER_LIST:
    case CURLOPT_COOKIEFILE:
    case CURLOPT_COOKIEJAR:
    case CURLOPT_LOGIN_OPTIONS:
    case CURLOPT_XOAUTH2_BEARER:
    case CURLOPT_PROXYHEADER:
    case CURLOPT_RESOLVE:
      result = CURLE_NOT_BUILT_IN;
      break;
    default:
      result = CURLE_UNKNOWN_OPTION;
      break;
  }
#undef STRING_OPTION
  va_end(arguments);
  return result;
}

static CURLcode prepare_transfer(DollyEasy *easy, DollyTransfer *transfer) {
  if (!valid_easy(easy) || easy->url == NULL) return CURLE_URL_MALFORMAT;
  reset_result(easy);
  const unsigned protocol = strncasecmp(easy->url, "http://", 7) == 0 ? PROTOCOL_HTTP :
      strncasecmp(easy->url, "https://", 8) == 0 ? PROTOCOL_HTTPS : 0;
  /* The broker takes absolute http: and https: URLs and paths of its site. */
  if (easy->url[0] != '/' && !(easy->protocols & protocol)) return CURLE_UNSUPPORTED_PROTOCOL;

  unsigned char *body = NULL;
  size_t body_size = 0;
  CURLcode result = collect_upload(easy, &body, &body_size);
  if (result != CURLE_OK) return result;

  char *headers = NULL;
  size_t headers_length = 0;
  size_t headers_capacity = 0;
  for (struct curl_slist *line = easy->headers; line != NULL; line = line->next) {
    if (!append_header(&headers, &headers_length, &headers_capacity, line->data))
      result = CURLE_OUT_OF_MEMORY;
  }
  if (result == CURLE_OK && easy->range != NULL) {
    size_t length = strlen(easy->range) + sizeof("Range: bytes=");
    char *line = malloc(length);
    if (line == NULL) result = CURLE_OUT_OF_MEMORY;
    else {
      snprintf(line, length, "Range: bytes=%s", easy->range);
      if (!append_header(&headers, &headers_length, &headers_capacity, line))
        result = CURLE_OUT_OF_MEMORY;
      free(line);
    }
  }
  char *authorization = basic_authorization(easy);
  if (result == CURLE_OK && authorization != NULL &&
      !append_header(&headers, &headers_length, &headers_capacity,
                     authorization)) {
    result = CURLE_OUT_OF_MEMORY;
  }
  free(authorization);
  if (result != CURLE_OK) {
    free(headers);
    free(body);
    return result;
  }

  const char *method = easy->custom_method != NULL ? easy->custom_method :
                       easy->nobody ? "HEAD" :
                       easy->upload ? "PUT" :
                       easy->post ? "POST" : "GET";
  if (easy->debug_function != NULL && easy->verbose) {
    easy->debug_function((CURL *)easy, CURLINFO_HEADER_OUT,
                         headers == NULL ? "" : headers,
                         headers_length, easy->debug_data);
    if (body_size != 0) {
      easy->debug_function((CURL *)easy, CURLINFO_DATA_OUT, (char *)body,
                           body_size, easy->debug_data);
    }
  }

  transfer->method = method;
  transfer->headers = headers;
  transfer->body = body;
  transfer->body_size = body_size;
  transfer->prepared = 1;
  return CURLE_OK;
}

static void dispose_transfer(DollyTransfer *transfer) {
  if (transfer->sequence != 0) (void)dolly_http_cancel(transfer->sequence);
  free(transfer->headers);
  free(transfer->body);
  dolly_http_response_dispose(&transfer->response);
  memset(transfer, 0, sizeof(*transfer));
}

// At most one record per call. Easy and multi use the same transfer engine.
static int advance_transfer(DollyEasy *easy, DollyTransfer *transfer, CURLcode *result) {
  int status = 0;
  transfer->progressed = 0;
  if (!transfer->prepared) {
    *result = prepare_transfer(easy, transfer);
    if (*result != CURLE_OK) return 1;
    transfer->deadline = easy->timeout_milliseconds == 0 ? 0
        : monotonic_milliseconds() + (double)easy->timeout_milliseconds;
  }
  if (transfer->deadline != 0 && monotonic_milliseconds() >= transfer->deadline) {
    status = -ETIMEDOUT;
    goto finished;
  }
  if (transfer->sequence == 0) {
    status = dolly_http_start(transfer->method, easy->url, transfer->headers,
        transfer->body, transfer->body_size,
        easy->follow ? DOLLY_HTTP_FOLLOW_REDIRECTS : 0, &transfer->sequence);
    if (status == -EBUSY) return 0;
    if (status != 0) goto finished;
    free(transfer->headers); transfer->headers = NULL;
    free(transfer->body); transfer->body = NULL;
  }
  unsigned char bytes[DOLLY_HTTP_CHUNK_CAPACITY];
  dolly_http_chunk chunk = {0};
  status = dolly_http_poll(transfer->sequence, &chunk, bytes, sizeof(bytes));
  if (status == 0) return 0;
  if (status < 0) goto finished;
  transfer->progressed = 1;
  status = -(int)chunk.error;
  if (chunk.status != 0) easy->response_code = transfer->response.status = chunk.status;
  CallbackContext callback = {.easy = easy, .response = &transfer->response};
  if (status == 0 && chunk.kind == DOLLY_HTTP_KIND_URL) {
    if (!append_bytes(&transfer->response.effective_url, &transfer->url_length,
                      &transfer->url_capacity, bytes, chunk.length)) status = -ENOMEM;
  } else if (status == 0 && chunk.kind == DOLLY_HTTP_KIND_HEADER) {
    /* The URL comes before the headers: from the first header on it is the handle's, as curl's
     * CURLINFO_EFFECTIVE_URL is during a transfer, a redirect the broker followed included. */
    if (transfer->response.effective_url != NULL) {
      free(easy->effective_url);
      easy->effective_url = transfer->response.effective_url;
      transfer->response.effective_url = NULL;
      transfer->url_length = transfer->url_capacity = 0;
    }
    if (perform_header(bytes, chunk.length, &callback) != chunk.length) status = -ECANCELED;
  } else if (status == 0 && chunk.kind == DOLLY_HTTP_KIND_BODY && !easy->nobody) {
    easy->received += (double)chunk.length;
    if (perform_write(bytes, chunk.length, &callback) != chunk.length) status = -ECANCELED;
  }
  if (chunk.eof) transfer->sequence = 0;
  if (status == 0 && !chunk.eof) return 0;
finished:
  if (transfer->response.effective_url != NULL) {
    free(easy->effective_url);
    easy->effective_url = transfer->response.effective_url;
    transfer->response.effective_url = NULL;
  }
  *result = status != 0 ? map_http_error(status) :
      easy->fail_on_error && easy->response_code >= 400 ? CURLE_HTTP_RETURNED_ERROR : CURLE_OK;
  dispose_transfer(transfer);
  if (*result != CURLE_OK && easy->error_buffer != NULL)
    snprintf(easy->error_buffer, CURL_ERROR_SIZE, "%s",
        status < 0 && status != -ECANCELED ? dolly_http_error_message(-status) : curl_easy_strerror(*result));
  return 1;
}

/* Advances a transfer, then reports to the progress callback, which may end
 * it. Both totals are 0, unknown: Fetch delivers decoded bytes and may hide
 * Content-Encoding, so Content-Length does not count them. */
static int poll_transfer(DollyEasy *easy, DollyTransfer *transfer, CURLcode *result) {
  const int finished = advance_transfer(easy, transfer, result);
  if ((finished && *result != CURLE_OK) || !easy->progress || easy->progress_function == NULL ||
      easy->progress_function(easy->progress_data, 0, easy->received, 0, 0) == 0) return finished;
  dispose_transfer(transfer);
  *result = CURLE_ABORTED_BY_CALLBACK;
  if (easy->error_buffer != NULL)
    snprintf(easy->error_buffer, CURL_ERROR_SIZE, "%s", curl_easy_strerror(*result));
  return 1;
}

CURLcode curl_easy_perform(CURL *handle) {
  DollyTransfer transfer = {0};
  CURLcode result = CURLE_OK;
  while (!poll_transfer((DollyEasy *)handle, &transfer, &result))
    if (!transfer.progressed) usleep(10000);
  dispose_transfer(&transfer);
  return result;
}

CURLcode curl_easy_getinfo(CURL *handle, CURLINFO info, ...) {
  DollyEasy *easy = (DollyEasy *)handle;
  if (!valid_easy(easy)) return CURLE_BAD_FUNCTION_ARGUMENT;
  va_list arguments;
  va_start(arguments, info);
  CURLcode result = CURLE_OK;
  switch (info) {
    case CURLINFO_EFFECTIVE_URL: *va_arg(arguments, char **) = easy->effective_url; break;
    case CURLINFO_CONTENT_TYPE: *va_arg(arguments, char **) = easy->content_type; break;
    case CURLINFO_RESPONSE_CODE: *va_arg(arguments, long *) = easy->response_code; break;
    case CURLINFO_HTTP_CONNECTCODE: *va_arg(arguments, long *) = easy->connect_code; break;
    case CURLINFO_HTTPAUTH_AVAIL: *va_arg(arguments, long *) = easy->auth_available; break;
    case CURLINFO_RETRY_AFTER: *va_arg(arguments, curl_off_t *) = easy->retry_after; break;
    case CURLINFO_PRIVATE: *va_arg(arguments, void **) = easy->private_data; break;
    default: result = CURLE_UNKNOWN_OPTION; break;
  }
  va_end(arguments);
  return result;
}

char *curl_easy_escape(CURL *handle, const char *string, int length) {
  (void)handle;
  if (string == NULL || length < 0) return NULL;
  size_t input_length = length == 0 ? strlen(string) : (size_t)length;
  if (input_length > (SIZE_MAX - 1) / 3) return NULL;
  char *encoded = malloc(input_length * 3 + 1);
  if (encoded == NULL) return NULL;
  static const char hex[] = "0123456789ABCDEF";
  size_t output = 0;
  for (size_t index = 0; index < input_length; index++) {
    unsigned char byte = (unsigned char)string[index];
    if (isalnum(byte) || byte == '-' || byte == '.' || byte == '_' || byte == '~') {
      encoded[output++] = (char)byte;
    } else {
      encoded[output++] = '%';
      encoded[output++] = hex[byte >> 4];
      encoded[output++] = hex[byte & 15];
    }
  }
  encoded[output] = '\0';
  return encoded;
}

void curl_free(void *pointer) { free(pointer); }

/* The URL API as far as programs use it: a whole URL, with its user name and password apart, so
 * that either is replaced or removed (Git takes a URL's credentials out so). The other parts are
 * not kept apart, and no flag is: setting or getting one is refused, CURLUE_UNKNOWN_PART. */
struct Curl_URL {
  char *head; /* "scheme://" */
  char *user, *password;
  char *rest; /* host and what follows it */
};

static void clear_url(CURLU *handle) {
  free(handle->head); free(handle->user); free(handle->password); free(handle->rest);
  *handle = (CURLU){0};
}

static char *copy_span(const char *start, const char *end) {
  return start == NULL ? NULL : strndup(start, (size_t)(end - start));
}

CURLU *curl_url(void) { return calloc(1, sizeof(CURLU)); }

void curl_url_cleanup(CURLU *handle) {
  if (handle == NULL) return;
  clear_url(handle);
  free(handle);
}

CURLU *curl_url_dup(const CURLU *in) {
  CURLU *copy = in == NULL ? NULL : curl_url();
  if (copy == NULL) return NULL;
  copy->head = in->head == NULL ? NULL : strdup(in->head);
  copy->user = in->user == NULL ? NULL : strdup(in->user);
  copy->password = in->password == NULL ? NULL : strdup(in->password);
  copy->rest = in->rest == NULL ? NULL : strdup(in->rest);
  if ((in->head != NULL && copy->head == NULL) || (in->user != NULL && copy->user == NULL) ||
      (in->password != NULL && copy->password == NULL) || (in->rest != NULL && copy->rest == NULL)) {
    curl_url_cleanup(copy);
    return NULL;
  }
  return copy;
}

/* scheme://[user[:password]@]rest, as set_url reads a URL's credentials. */
static CURLUcode parse_url(CURLU *parsed, const char *url) {
  const char *authority = strstr(url, "://");
  if (authority == NULL || authority == url) return CURLUE_MALFORMED_INPUT;
  authority += 3;
  const char *at = NULL;
  for (const char *byte = authority; *byte != '\0' && strchr("/?#", *byte) == NULL; byte++)
    if (*byte == '@') at = byte;
  const char *colon = at == NULL ? NULL : memchr(authority, ':', (size_t)(at - authority));
  parsed->head = copy_span(url, authority);
  parsed->user = at == NULL ? NULL : copy_span(authority, colon != NULL ? colon : at);
  parsed->password = colon == NULL ? NULL : copy_span(colon + 1, at);
  parsed->rest = strdup(at == NULL ? authority : at + 1);
  if (parsed->head == NULL || parsed->rest == NULL || (at != NULL && parsed->user == NULL) ||
      (colon != NULL && parsed->password == NULL)) return CURLUE_OUT_OF_MEMORY;
  return CURLUE_OK;
}

CURLUcode curl_url_set(CURLU *handle, CURLUPart what, const char *part, unsigned int flags) {
  if (handle == NULL) return CURLUE_BAD_HANDLE;
  if (flags != 0) return CURLUE_UNKNOWN_PART;
  if (what == CURLUPART_URL) {
    CURLU parsed = {0};
    CURLUcode result = part == NULL ? CURLUE_OK : parse_url(&parsed, part);
    if (result != CURLUE_OK) {
      clear_url(&parsed);
      return result;
    }
    clear_url(handle);
    *handle = parsed;
    return CURLUE_OK;
  }
  if (what != CURLUPART_USER && what != CURLUPART_PASSWORD) return CURLUE_UNKNOWN_PART;
  char **field = what == CURLUPART_USER ? &handle->user : &handle->password;
  char *copy = part == NULL ? NULL : strdup(part);
  if (part != NULL && copy == NULL) return CURLUE_OUT_OF_MEMORY;
  free(*field);
  *field = copy;
  return CURLUE_OK;
}

CURLUcode curl_url_get(const CURLU *handle, CURLUPart what, char **part, unsigned int flags) {
  if (handle == NULL) return CURLUE_BAD_HANDLE;
  if (part == NULL) return CURLUE_BAD_PARTPOINTER;
  *part = NULL;
  if (flags != 0) return CURLUE_UNKNOWN_PART;
  if (what == CURLUPART_USER || what == CURLUPART_PASSWORD) {
    const char *value = what == CURLUPART_USER ? handle->user : handle->password;
    if (value == NULL) return what == CURLUPART_USER ? CURLUE_NO_USER : CURLUE_NO_PASSWORD;
    *part = strdup(value);
    return *part == NULL ? CURLUE_OUT_OF_MEMORY : CURLUE_OK;
  }
  if (what != CURLUPART_URL) return CURLUE_UNKNOWN_PART;
  if (handle->head == NULL) return CURLUE_NO_SCHEME;
  const char *user = handle->user != NULL ? handle->user : "";
  const char *password = handle->password != NULL ? handle->password : NULL;
  int login = handle->user != NULL || password != NULL;
  size_t length = strlen(handle->head) + strlen(user) + (password != NULL ? strlen(password) + 1 : 0) +
                  (login ? 1 : 0) + strlen(handle->rest) + 1;
  *part = malloc(length);
  if (*part == NULL) return CURLUE_OUT_OF_MEMORY;
  snprintf(*part, length, "%s%s%s%s%s%s", handle->head, user, password != NULL ? ":" : "",
           password != NULL ? password : "", login ? "@" : "", handle->rest);
  return CURLUE_OK;
}

struct curl_slist *curl_slist_append(struct curl_slist *list,
                                     const char *string) {
  if (string == NULL) return NULL;
  struct curl_slist *node = malloc(sizeof(*node));
  if (node == NULL) return NULL;
  node->data = strdup(string);
  node->next = NULL;
  if (node->data == NULL) {
    free(node);
    return NULL;
  }
  if (list == NULL) return node;
  struct curl_slist *tail = list;
  while (tail->next != NULL) tail = tail->next;
  tail->next = node;
  return list;
}

void curl_slist_free_all(struct curl_slist *list) {
  while (list != NULL) {
    struct curl_slist *next = list->next;
    free(list->data);
    free(list);
    list = next;
  }
}

CURLM *curl_multi_init(void) {
  DollyMulti *multi = calloc(1, sizeof(*multi));
  if (multi != NULL) multi->magic = DOLLY_MULTI_MAGIC;
  return (CURLM *)multi;
}

CURLMcode curl_multi_add_handle(CURLM *multi_handle, CURL *easy_handle) {
  DollyMulti *multi = (DollyMulti *)multi_handle;
  DollyEasy *easy = (DollyEasy *)easy_handle;
  if (!valid_multi(multi)) return CURLM_BAD_HANDLE;
  if (!valid_easy(easy)) return CURLM_BAD_EASY_HANDLE;
  DollyMultiEntry **tail = &multi->entries;
  while (*tail != NULL) {
    if ((*tail)->easy == easy) return CURLM_ADDED_ALREADY;
    tail = &(*tail)->next;
  }
  *tail = calloc(1, sizeof(**tail));
  if (*tail == NULL) return CURLM_OUT_OF_MEMORY;
  (*tail)->easy = easy;
  return CURLM_OK;
}

/* A handle this multi handle does not hold is removed as libcurl removes one in no multi handle:
 * CURLM_OK, so that a program can clean up a transfer that failed before it was added as any other
 * (libcurl's CURLM_BAD_EASY_HANDLE is for one held by another multi handle, not told apart here). */
CURLMcode curl_multi_remove_handle(CURLM *multi_handle, CURL *easy_handle) {
  DollyMulti *multi = (DollyMulti *)multi_handle;
  if (!valid_multi(multi)) return CURLM_BAD_HANDLE;
  if (!valid_easy((DollyEasy *)easy_handle)) return CURLM_BAD_EASY_HANDLE;
  DollyMultiEntry **entry = &multi->entries;
  while (*entry != NULL) {
    if ((*entry)->easy == (DollyEasy *)easy_handle) {
      DollyMultiEntry *removed = *entry;
      *entry = removed->next;
      dispose_transfer(&removed->transfer);
      free(removed);
      return CURLM_OK;
    }
    entry = &(*entry)->next;
  }
  return CURLM_OK;
}

CURLMcode curl_multi_perform(CURLM *multi_handle, int *running_handles) {
  DollyMulti *multi = (DollyMulti *)multi_handle;
  if (!valid_multi(multi)) return CURLM_BAD_HANDLE;
  if (running_handles == NULL) return CURLM_BAD_FUNCTION_ARGUMENT;
  *running_handles = 0;
  for (DollyMultiEntry *entry = multi->entries; entry != NULL; entry = entry->next) {
    if (!entry->complete) {
      entry->complete = poll_transfer(entry->easy, &entry->transfer, &entry->result);
      if (!entry->complete) ++*running_handles;
    }
  }
  return CURLM_OK;
}

CURLMsg *curl_multi_info_read(CURLM *multi_handle, int *messages_in_queue) {
  DollyMulti *multi = (DollyMulti *)multi_handle;
  if (!valid_multi(multi) || messages_in_queue == NULL) return NULL;
  DollyMultiEntry *selected = NULL;
  int count = 0;
  for (DollyMultiEntry *entry = multi->entries; entry != NULL; entry = entry->next) {
    if (entry->complete && !entry->reported) {
      if (selected == NULL) selected = entry;
      count++;
    }
  }
  if (selected == NULL) {
    *messages_in_queue = 0;
    return NULL;
  }
  selected->reported = 1;
  multi->message.msg = CURLMSG_DONE;
  multi->message.easy_handle = (CURL *)selected->easy;
  multi->message.data.result = selected->result;
  *messages_in_queue = count - 1;
  return &multi->message;
}

CURLMcode curl_multi_fdset(CURLM *multi_handle, fd_set *read_fd_set,
                           fd_set *write_fd_set, fd_set *exc_fd_set,
                           int *max_fd) {
  (void)read_fd_set;
  (void)write_fd_set;
  (void)exc_fd_set;
  if (!valid_multi((DollyMulti *)multi_handle)) return CURLM_BAD_HANDLE;
  if (max_fd == NULL) return CURLM_BAD_FUNCTION_ARGUMENT;
  *max_fd = -1;
  return CURLM_OK;
}

CURLMcode curl_multi_timeout(CURLM *multi_handle, long *milliseconds) {
  if (!valid_multi((DollyMulti *)multi_handle)) return CURLM_BAD_HANDLE;
  if (milliseconds == NULL) return CURLM_BAD_FUNCTION_ARGUMENT;
  *milliseconds = -1;
  for (DollyMultiEntry *entry = ((DollyMulti *)multi_handle)->entries; entry != NULL; entry = entry->next) {
    if (entry->complete) continue;
    *milliseconds = entry->transfer.progressed ? 0 : 10;
    if (*milliseconds == 0) break;
  }
  return CURLM_OK;
}

/* Transfers have no descriptor to wait on: sleeps until the next poll is due.
 * Waiting on a caller's descriptors as well is refused. */
CURLMcode curl_multi_wait(CURLM *multi_handle, struct curl_waitfd extra_fds[],
                          unsigned int extra_nfds, int timeout_ms, int *numfds) {
  (void)extra_fds;
  long due;
  const CURLMcode result = curl_multi_timeout(multi_handle, &due);
  if (result != CURLM_OK) return result;
  if (extra_nfds != 0 || timeout_ms < 0) return CURLM_BAD_FUNCTION_ARGUMENT;
  if (due > timeout_ms) due = timeout_ms;
  if (due > 0) usleep((useconds_t)due * 1000);
  if (numfds != NULL) *numfds = 0;
  return CURLM_OK;
}

/* PIPELINING and MAX_HOST_CONNECTIONS only steer how libcurl opens and shares
 * connections. Over Fetch the browser does that by its own rules and no
 * response differs, so they are accepted. The socket and timer callbacks and
 * server push change what an application is told, and stay refused. */
CURLMcode curl_multi_setopt(CURLM *multi_handle, CURLMoption option, ...) {
  if (!valid_multi((DollyMulti *)multi_handle)) return CURLM_BAD_HANDLE;
  return option == CURLMOPT_PIPELINING || option == CURLMOPT_MAX_HOST_CONNECTIONS
      ? CURLM_OK : CURLM_UNKNOWN_OPTION;
}

CURLMcode curl_multi_cleanup(CURLM *multi_handle) {
  DollyMulti *multi = (DollyMulti *)multi_handle;
  if (!valid_multi(multi)) return CURLM_BAD_HANDLE;
  DollyMultiEntry *entry = multi->entries;
  while (entry != NULL) {
    DollyMultiEntry *next = entry->next;
    dispose_transfer(&entry->transfer);
    free(entry);
    entry = next;
  }
  multi->magic = 0;
  free(multi);
  return CURLM_OK;
}

const char *curl_easy_strerror(CURLcode error) {
  switch (error) {
    case CURLE_OK: return "No error";
    case CURLE_UNSUPPORTED_PROTOCOL: return "Unsupported protocol";
    case CURLE_FAILED_INIT: return "Initialization failed";
    case CURLE_URL_MALFORMAT: return "Malformed URL";
    case CURLE_NOT_BUILT_IN: return "Feature not provided by browser Fetch";
    case CURLE_COULDNT_CONNECT: return dolly_http_error_message(EIO);
    case CURLE_REMOTE_ACCESS_DENIED: return dolly_http_error_message(EACCES);
    case CURLE_TOO_LARGE: return dolly_http_error_message(EDQUOT);
    case CURLE_FILESIZE_EXCEEDED: return dolly_http_error_message(E2BIG);
    case CURLE_OPERATION_TIMEDOUT: return dolly_http_error_message(ETIMEDOUT);
    case CURLE_HTTP_RETURNED_ERROR: return "HTTP response was an error";
    case CURLE_WRITE_ERROR: return "Response callback rejected data";
    case CURLE_READ_ERROR: return "Request callback failed";
    case CURLE_OUT_OF_MEMORY: return "Out of memory";
    case CURLE_ABORTED_BY_CALLBACK: return "Aborted by callback";
    case CURLE_BAD_FUNCTION_ARGUMENT: return "Bad function argument";
    case CURLE_UNKNOWN_OPTION: return "Unsupported libcurl option";
    default: return "libcurl Fetch compatibility error";
  }
}

const char *curl_multi_strerror(CURLMcode error) {
  switch (error) {
    case CURLM_OK: return "No error";
    case CURLM_BAD_HANDLE: return "Invalid multi handle";
    case CURLM_BAD_EASY_HANDLE: return "Invalid easy handle";
    case CURLM_OUT_OF_MEMORY: return "Out of memory";
    case CURLM_ADDED_ALREADY: return "Easy handle already added";
    case CURLM_BAD_FUNCTION_ARGUMENT: return "Bad function argument";
    case CURLM_UNKNOWN_OPTION: return "Unsupported libcurl multi option";
    default: return "libcurl Fetch multi error";
  }
}

char *curl_version(void) {
  static char version[] = "libcurl/" LIBCURL_VERSION " Dolly Fetch";
  return version;
}

curl_version_info_data *curl_version_info(CURLversion age) {
  static const char *protocols[] = {"http", "https", NULL};
  static const char *features[] = {"SSL", NULL};
  static curl_version_info_data info = {
      .age = CURLVERSION_NOW,
      .version = LIBCURL_VERSION " (Dolly Fetch)",
      .version_num = LIBCURL_VERSION_NUM,
      .host = "wasm64-unknown-dolly",
      .features = CURL_VERSION_SSL,
      .ssl_version = "browser Fetch",
      .protocols = protocols,
      .feature_names = features,
  };
  (void)age;
  return &info;
}
