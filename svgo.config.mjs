export default {
  plugins: [
    {
      name: 'inlineStyles',
      params: { onlyMatchedOnce: false }, // .cls-1 is used by several paths
    },
  ],
};