import path from "node:path";
import { fileURLToPath } from "node:url";
import { rspack } from "@rspack/core";
import solid from "@solidjs/babel-plugin";

const root = path.dirname(fileURLToPath(import.meta.url));
const xsolid = path.join(root, "node_modules/xsolid");
const dom = path.join(xsolid, "packages/dom/src");

export default {
  context: root,
  entry: "./src/main.jsx",
  output: {
    path: path.join(root, "dist"),
    filename: "assets/[name].[contenthash:8].js",
    cssFilename: "assets/[name].[contenthash:8].css",
    assetModuleFilename: "assets/[name].[contenthash:8][ext]",
    publicPath: "auto",
    clean: true,
  },
  experiments: { css: true },
  resolve: {
    alias: { "@xsolid/dom$": path.join(dom, "index.ts") },
    extensionAlias: { ".js": [".js", ".ts"] },
  },
  module: {
    rules: [
      {
        test: /\.jsx$/,
        include: path.join(root, "src"),
        use: {
          loader: "babel-loader",
          options: {
            babelrc: false,
            configFile: false,
            plugins: [[solid, {
              generate: "universal",
              moduleName: "@xsolid/dom",
              builtIns: ["For", "Show"],
            }]],
          },
        },
      },
      {
        test: /\.ts$/,
        include: dom,
        loader: "builtin:swc-loader",
        options: {
          jsc: { parser: { syntax: "typescript" }, target: "es2022" },
        },
      },
      { test: /\.css$/, type: "css" },
      { test: /\.(avif|woff2)$/, type: "asset/resource" },
    ],
  },
  plugins: [
    new rspack.HtmlRspackPlugin({ template: "./index.html" }),
    new rspack.CopyRspackPlugin({
      patterns: [
        { from: "assets/vela-mark.svg", to: "vela-mark.svg" },
        { from: path.join(xsolid, "LICENSE"), to: "licenses/xsolid.txt" },
        { from: "node_modules/rxjs/LICENSE.txt", to: "licenses/rxjs.txt" },
        { from: "node_modules/@fontsource-variable/newsreader/LICENSE", to: "licenses/newsreader.txt" },
        { from: "node_modules/@fontsource-variable/inter/LICENSE", to: "licenses/inter.txt" },
      ],
    }),
  ],
  devServer: {
    host: "127.0.0.1",
    port: 4173,
    hot: false,
    liveReload: true,
  },
};
