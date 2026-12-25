"use strict"

export const modelContextImpl = doc => () => doc.modelContext
export const registerToolImpl = context => tool => options => async () => context.registerTool(tool, options)
