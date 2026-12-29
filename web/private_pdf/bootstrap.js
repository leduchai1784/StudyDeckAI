// Register a lazy same-origin parser before Flutter starts. No PDF library is
// requested until the learner actually selects a PDF.
globalThis.studyDeckParsePrivatePdf = async (bytes) => {
  let timer;
  try {
    // Bound the initial tiny bridge import as well as the worker's own
    // ten-second deadline. A late import never begins extraction.
    const {extractPrivatePdf} = await Promise.race([
      import("./bridge.mjs"),
      new Promise((_, reject) => { timer = setTimeout(reject, 1500); }),
    ]);
    clearTimeout(timer);
    return JSON.stringify(await extractPrivatePdf(bytes));
  } catch (_) {
    return JSON.stringify({status: "unavailable"});
  } finally {
    clearTimeout(timer);
  }
};
