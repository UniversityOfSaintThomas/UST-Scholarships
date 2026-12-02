/**
 * Small helpers for the document upload on the Emergency Grant page. Kept free of any LWC imports so they can be
 * unit tested.
 */

/**
 * For example "a .pdf, .doc, or .docx".
 *
 * @param {string[]} extensions The allowed extensions, each with a leading dot.
 * @returns {string} The extensions as readable text.
 */
export function allowedExtensionsText(extensions) {
    const list = extensions || [];
    if (list.length <= 1) {
        return list.join("");
    }
    return `${list.slice(0, -1).join(", ")}, or ${list[list.length - 1]}`;
}

/**
 * The text under the upload button.
 *
 * @param {number} uploadedCount How many documents are on the application.
 * @param {number} maxDocuments The most documents the application can have.
 * @param {string[]} extensions The allowed extensions, each with a leading dot.
 * @returns {string} The help text.
 */
export function uploadHelpText(uploadedCount, maxDocuments, extensions) {
    const remaining = Math.max(maxDocuments - uploadedCount, 0);
    if (remaining === 0) {
        return `You have uploaded the maximum of ${maxDocuments} documents. Remove one to upload another.`;
    }
    return `You can upload ${remaining} more ${remaining === 1 ? "document" : "documents"} (${uploadedCount} of ` +
        `${maxDocuments} uploaded). Accepted file types: ${allowedExtensionsText(extensions)}.`;
}
