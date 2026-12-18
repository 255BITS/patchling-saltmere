// Inlined by tools/build.py, so a dropped connection cannot strand a
// separate loader dependency. Only the static host needs these helpers.
async function transfer(request) {
  for (const delay of [350, 1200]) {
    try {
      return await request();
    } catch (error) {
      // A disconnected fetch rejects with TypeError. A broken image
      // rejects decode() with EncodingError. Never retry game logic.
      if (!['TypeError', 'NetworkError', 'EncodingError'].includes(error.name)) throw error;
      await new Promise(resolve => setTimeout(resolve, delay));
    }
  }
  return request();
}

function downloadFile(url, options) {
  return transfer(async () => {
    const response = await fetch(url, options);
    // Preserve HTTP errors for the caller. Read inside the retry boundary
    // as a connection can break after the headers have arrived.
    if (!response.ok) return response;
    return new Response(await response.blob());
  });
}

function downloadArt(path) {
  return transfer(async () => {
    const image = new Image();
    image.src = path;
    await image.decode();
    return image;
  });
}
