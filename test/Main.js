"use strict"

export const documentWithoutTools = () => ({})
export const documentWithTools = registerTool => () => ({ modelContext: { registerTool } })
