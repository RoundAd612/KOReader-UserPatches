-- 2-folder-stack-order.lua
-- Project: Title user patch for KOReader
-- Fixes folder cover stacks so they are deterministic, based on filename order, displayed with the first book in the series on top
-- Overrides ptutil.query_cover_paths() to sort books by filename ASC
-- Requires filenames include series numbers like "(1)", "(2)", etc.
-- Overrides ptutil.build_cover_images() to reverse the final 4 covers so the lowest-numbered book appears visually on top of the stack
-- Only the first 4 books are used for the folder stack display
-- Does not rely on series metadata (series_index), so it is robust even if metadata is missing or inconsistent
-- Each series needs to be in a single folder

local userpatch = require("userpatch")
local logger = require("logger")

local function patchCoverBrowser(plugin)
    local ok, ptutil = pcall(require, "ptutil")
    if not ok or type(ptutil) ~= "table" then
        logger.warn("Stable Stack: could not load ptutil")
        return
    end

    if type(ptutil.query_cover_paths) ~= "function" then
        logger.warn("Stable Stack: query_cover_paths not found")
        return
    end

    if type(ptutil.build_cover_images) ~= "function" then
        logger.warn("Stable Stack: build_cover_images not found")
        return
    end

    local old_query_cover_paths = ptutil.query_cover_paths
    local old_build_cover_images = ptutil.build_cover_images

    ptutil.query_cover_paths = function(folder, include_subfolders)
        local ok_sq3, SQ3 = pcall(require, "lua-ljsqlite3/init")
        if not ok_sq3 or not SQ3 then
            logger.warn("Stable Stack: could not load lua-ljsqlite3/init")
            return old_query_cover_paths(folder, include_subfolders)
        end

        local DataStorage = require("datastorage")
        local util = require("util")

        if not util.directoryExists(folder) then
            return nil
        end

        local db_path = DataStorage:getSettingsDir() .. "/PT_bookinfo_cache.sqlite3"
        local db = SQ3.open(db_path)
        if not db then
            logger.warn("Stable Stack: failed to open DB: " .. db_path)
            return old_query_cover_paths(folder, include_subfolders)
        end

        db:set_busy_timeout(5000)

        local safe_folder = folder:gsub("'", "''"):gsub(";", "_")

        local query
        if include_subfolders then
            query = string.format([[
                SELECT directory, filename FROM bookinfo
                WHERE directory LIKE '%s/%%' AND has_cover = 'Y'
                ORDER BY filename ASC
                LIMIT 16;
            ]], safe_folder)
        else
            query = string.format([[
                SELECT directory, filename FROM bookinfo
                WHERE directory = '%s/' AND has_cover = 'Y'
                ORDER BY filename ASC
                LIMIT 16;
            ]], safe_folder)
        end

        local res = db:exec(query)
        db:close()
        return res
    end

    ptutil.build_cover_images = function(db_res, max_w, max_h)
        local covers = old_build_cover_images(db_res, max_w, max_h)

        if type(covers) ~= "table" or #covers <= 1 then
            return covers
        end

        local reversed = {}
        for i = #covers, 1, -1 do
            reversed[#reversed + 1] = covers[i]
        end

        return reversed
    end

    logger.info("Stable Stack: patched query_cover_paths + build_cover_images")
end

userpatch.registerPatchPluginFunc("coverbrowser", patchCoverBrowser)
logger.info("Stable Stack: registered")