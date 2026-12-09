export const repository = "https://github.com/aiomni/vela";
export const releasesUrl = `${repository}/releases`;
export const releasesApi = "https://api.github.com/repos/aiomni/vela/releases?per_page=12";

export function selectDownload(releases) {
  for (const release of releases) {
    const tag = release.tag_name;
    if (release.draft || release.prerelease || !/^v\d+\.\d+\.\d+$/.test(tag)) continue;

    const version = tag.slice(1);
    const prefix = `Vela-${version}-macOS-arm64`;
    const base = `${releasesUrl}/download/${tag}`;
    const findAsset = (name) => release.assets.find((asset) =>
      asset.name === name && asset.state === "uploaded" &&
      asset.size > 0 && asset.browser_download_url === `${base}/${name}`
    );

    for (const [suffix, checksumName] of [
      ["signed", "SHA256SUMS"],
      ["locally-signed", "SHA256SUMS-locally-signed"],
    ]) {
      const diskImage = findAsset(`${prefix}-${suffix}.dmg`);
      if (!diskImage) continue;

      return {
        version,
        downloadUrl: diskImage.browser_download_url,
        notesUrl: `${releasesUrl}/tag/${tag}`,
        size: diskImage.size,
        checksumUrl: findAsset(checksumName)?.browser_download_url,
      };
    }
  }

  return null;
}
