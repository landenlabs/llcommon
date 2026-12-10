//-------------------------------------------------------------------------------------------------
//
// File: directory.cpp   Author: Dennis Lang  Desc: Get files from directories
//
//-------------------------------------------------------------------------------------------------
//
// Author: Dennis Lang - 2026
// https://landenlabs.com
//
// ----- License ----
//
// Copyright (c) 2026 Dennis Lang
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies
// of the Software, and to permit persons to whom the Software is furnished to do
// so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
// FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
// COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
// IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
// CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

#include "ll_stdhdr.hpp"
#include "directory.hpp"

#include <iostream>
#include <vector>

const char EXTN_CHAR = '.';
const char* BACKUP_SUFFIX = "_tmp";

static DirUtil::LinkCnts linkCnts;
DirUtil::LinkCnts DirUtil::getLinkCnts() {
    return linkCnts;
}

#ifdef HAVE_WIN
#define byte win_byte_override  // Fix for c++ v17
#include <windows.h>
#undef byte                     // Fix for c++ v17
#include <io.h>

typedef unsigned short mode_t;

static const mode_t S_IRUSR = mode_t(_S_IREAD);     //  read by user
static const mode_t S_IWUSR = mode_t(_S_IWRITE);    //  write by user
#define chmod _chmod

const lstring ANY("\\*");
const lstring Directory_files::SLASH = "\\";
const char Directory_files::SLASH_CHAR = '\\';
const lstring Directory_files::SLASH2 = "\\\\";

//-------------------------------------------------------------------------------------------------
// Return true if attribute is a Directory
inline static bool isDir(DWORD attr) {
    return (attr != -1) && ((attr & FILE_ATTRIBUTE_DIRECTORY) != 0);
}

//-------------------------------------------------------------------------------------------------
// Return 'clean' full path, remove extra slashes.
// GetFullPathName returns the required size (incl. terminator) when the buffer is too
// small and leaves the buffer untouched, so retry with a heap buffer rather than copying
// uninitialized stack memory. On failure fname is left unchanged.
static lstring& GetFullPath(lstring& fname) {
    char fullPath[MAX_PATH];
    DWORD len = GetFullPathName(fname, ARRAYSIZE(fullPath), fullPath, NULL);
    if (len == 0)
        return fname;
    if (len < ARRAYSIZE(fullPath)) {
        fname = fullPath;
        return fname;
    }
    std::vector<char> bigPath(len);
    len = GetFullPathName(fname, (DWORD)bigPath.size(), bigPath.data(), NULL);
    if (len > 0 && len < bigPath.size())
        fname = bigPath.data();
    return fname;
}

//-------------------------------------------------------------------------------------------------
// True for the "." and ".." entries.
inline static bool isDotDir(const WIN32_FIND_DATA& ent) {
    return isDir(ent.dwFileAttributes)
        && strspn(ent.cFileName, ".") == strlen(ent.cFileName);
}

//-------------------------------------------------------------------------------------------------
// The ANSI find API replaces characters not representable in the active code page
// with '?' (never legal in a Windows file name). name() then falls back to the 8.3
// short name, but short names are often disabled (default on non-system volumes),
// leaving cAlternateFileName empty. An empty name made fullName() return the parent
// directory itself, so callers recursed into the same directory until their depth
// limit - exponential when several such entries exist. Skip those entries instead.
inline static bool isUnusableName(const WIN32_FIND_DATA& ent) {
    return strchr(ent.cFileName, '?') != nullptr && ent.cAlternateFileName[0] == '\0';
}

//-------------------------------------------------------------------------------------------------
// Return true if entry should be skipped by begin()/more().
static bool skipEntry(const WIN32_FIND_DATA& ent, const lstring& baseDir) {
    if (isDotDir(ent))
        return true;
    if (isUnusableName(ent)) {
        std::cerr << "Skipping entry with name not representable in code page "
            << GetACP() << " (and no 8.3 short name) in: " << baseDir << std::endl;
        return true;
    }
    return false;
}

//-------------------------------------------------------------------------------------------------
Directory_files::Directory_files(const lstring& dirName) :
    my_dir_hnd(INVALID_HANDLE_VALUE),
    my_dirName(dirName) {
}

//-------------------------------------------------------------------------------------------------
Directory_files::~Directory_files() {
    if (my_dir_hnd != INVALID_HANDLE_VALUE)
        FindClose(my_dir_hnd);
}

//-------------------------------------------------------------------------------------------------
void Directory_files::close() {
    if (my_dir_hnd != INVALID_HANDLE_VALUE) {
        FindClose(my_dir_hnd);
        my_dir_hnd = INVALID_HANDLE_VALUE;
    }
}

//-------------------------------------------------------------------------------------------------
bool Directory_files::begin() {
    close();

    lstring dir = my_dirName;
    if (dir.empty())
        dir = ".";    // Default to current directory

    DWORD attr = GetFileAttributes(dir);
    int err = GetLastError();       // Error 3 = invalid path.

    // Compute the absolute base directory (with trailing slash) once, so fullName()
    // is a plain string join instead of a GetFullPathName call per entry.
    if (isDir(attr)) {
        dir += ANY;
        my_baseDir = dir;
        my_baseDir.resize(my_baseDir.length() - 1);    // drop '*', keep trailing slash
        GetFullPath(my_baseDir);                        // "C:" -> "C:\", "." -> "C:\cwd\"
    } else { // pattern (e.g. "dir\*.txt") or plain file
        my_baseDir = dir;
        GetFullPath(my_baseDir);
        // Peel off the name/pattern part, keep trailing slash.
        size_t pos = my_baseDir.find_last_of(":/\\");
        if (pos != std::string::npos)
            my_baseDir.resize(pos + 1);
    }
    if (!my_baseDir.empty() && my_baseDir.back() != SLASH_CHAR && my_baseDir.back() != '/')
        my_baseDir += SLASH;

    // LARGE_FETCH uses bigger kernel buffers per call - fewer round trips on big
    // directories and network shares. FindExInfoStandard keeps cAlternateFileName
    // (8.3 name) populated, which name() needs as a fallback.
    my_dir_hnd = FindFirstFileEx(dir, FindExInfoStandard, &my_dirent,
        FindExSearchNameMatch, NULL, FIND_FIRST_EX_LARGE_FETCH);
    bool is_more = (my_dir_hnd != INVALID_HANDLE_VALUE);

    while (is_more && skipEntry(my_dirent, my_baseDir)) {
        is_more = (FindNextFile(my_dir_hnd, &my_dirent) != 0);
    }

    return is_more;
}

//-------------------------------------------------------------------------------------------------
bool Directory_files::more() {
    if (my_dir_hnd == INVALID_HANDLE_VALUE)
        return begin();

    bool is_more = false;
    if (my_dir_hnd != INVALID_HANDLE_VALUE) {
        // Determine if there any more files
        //   skip any dot-directories.
        do {
            is_more = (FindNextFile(my_dir_hnd, &my_dirent) != 0);
        } while (is_more && skipEntry(my_dirent, my_baseDir));

    }

    return is_more;
}

//-------------------------------------------------------------------------------------------------
// followLinks is ignored: the find data already reports directory symlinks and junctions
// as directories (use is_link() to skip them).
bool Directory_files::is_directory(bool /* followLinks */) const {
    return (my_dir_hnd != INVALID_HANDLE_VALUE && isDir(my_dirent.dwFileAttributes));
}

//-------------------------------------------------------------------------------------------------
// Only name-surrogate reparse points (symlinks, junctions/mount points) count as links.
// Other reparse tags - OneDrive/cloud placeholders, dedup, WCI, etc. - are ordinary
// files and folders whose contents must still be scanned.
bool Directory_files::is_link() const {
    if (my_dir_hnd == INVALID_HANDLE_VALUE)
        return false;
    if ((my_dirent.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) == 0)
        return false;
    DWORD tag = my_dirent.dwReserved0;  // reparse tag, valid when REPARSE_POINT is set
    return tag == IO_REPARSE_TAG_SYMLINK || tag == IO_REPARSE_TAG_MOUNT_POINT;
}

//-------------------------------------------------------------------------------------------------
bool Directory_files::fileSize(uint64_t& outSize) const {
    if (my_dir_hnd == INVALID_HANDLE_VALUE)
        return false;
    outSize = ((uint64_t)my_dirent.nFileSizeHigh << 32) | my_dirent.nFileSizeLow;
    return true;
}

//-------------------------------------------------------------------------------------------------
const char* Directory_files::name() const {
    if (my_dir_hnd == INVALID_HANDLE_VALUE)
        return nullptr;

    if (strchr(my_dirent.cFileName, '?') == nullptr)
        return my_dirent.cFileName;

    return my_dirent.cAlternateFileName;
}

//-------------------------------------------------------------------------------------------------
const lstring& Directory_files::fullName(lstring& fname) const {
    const char* entName = name();
    if (entName == nullptr) {
        fname.clear();
        return fname;
    }
    // my_baseDir is already absolute with a trailing slash (see begin()).
    fname = my_baseDir;
    fname += entName;
    return fname;
}

#else   // else not windows below

#include <unistd.h>
#include <stdlib.h>

const lstring Directory_files::SLASH = "/";
const char Directory_files::SLASH_CHAR = '/';
const lstring Directory_files::SLASH2 = "//";

//-------------------------------------------------------------------------------------------------
Directory_files::Directory_files(const lstring& dirName) {
    if (!DirUtil::fileExists(dirName)) {
        // Remove any wildcard are extra characters.
        DirUtil::getDir(my_baseDir, dirName);
        if (my_baseDir.empty())
            my_baseDir = ".";  // bare pattern with no directory prefix (e.g. "*.txt") - scan cwd
        if (realpath(my_baseDir.c_str(), my_fullname) == nullptr)
            snprintf(my_fullname, sizeof(my_fullname), "%s", my_baseDir.c_str());  // fall back rather than leave my_fullname uninitialized
    } else {
        if (realpath(dirName.c_str(), my_fullname) == nullptr)
            snprintf(my_fullname, sizeof(my_fullname), "%s", dirName.c_str());
    }
    my_baseDir = my_fullname;
    my_pDir = opendir(my_baseDir);
    my_is_more = (my_pDir != NULL);
}

//-------------------------------------------------------------------------------------------------
Directory_files::~Directory_files() {
    if (my_pDir != NULL)
        closedir(my_pDir);
}

//-------------------------------------------------------------------------------------------------
void Directory_files::close() {
    if (my_pDir != NULL) {
        closedir(my_pDir);
        my_pDir = NULL;
    }
    my_is_more = false;
}

//-------------------------------------------------------------------------------------------------
bool Directory_files::begin() {
    if (my_pDir == NULL)
        return false;
    rewinddir(my_pDir);
    my_is_more = true;
    return true;
}

//-------------------------------------------------------------------------------------------------
bool Directory_files::more() {
    if (my_is_more) {
        bool isDotDir;
        do {
            errno = 0;
            my_pDirEnt = readdir(my_pDir);
            if (my_pDirEnt == nullptr && errno != 0) {
                int error = errno;
                std::cerr << my_baseDir <<  " Eror=" << strerror(error) << std::endl;
            }
            my_is_more = my_pDirEnt != NULL;
            // Skip exactly "." and ".." (by name, so DT_UNKNOWN filesystems are covered too).
            isDotDir = my_is_more && my_pDirEnt->d_name[0] == '.' &&
                (my_pDirEnt->d_name[1] == '\0' ||
                 (my_pDirEnt->d_name[1] == '.' && my_pDirEnt->d_name[2] == '\0'));
        } while (isDotDir);   // was recursive (more() calling itself); loop avoids unbounded stack growth
    }

    return my_is_more;
}

//-------------------------------------------------------------------------------------------------
// Entry type without following links. Some filesystems (network, FUSE, older NFS) leave
// d_type as DT_UNKNOWN, so fall back to lstat() for those.
static unsigned char entryType(const Directory_files& dir, const struct dirent* ent) {
    if (ent == nullptr)
        return DT_UNKNOWN;
    if (ent->d_type != DT_UNKNOWN)
        return ent->d_type;
    lstring fname;
    dir.fullName(fname);
    struct stat sb;
    if (lstat(fname.c_str(), &sb) != 0)
        return DT_UNKNOWN;
    if (S_ISDIR(sb.st_mode))
        return DT_DIR;
    if (S_ISLNK(sb.st_mode))
        return DT_LNK;
    return DT_REG;
}

//-------------------------------------------------------------------------------------------------
bool Directory_files::is_directory(bool followLinks) const {
    unsigned char type = entryType(*this, my_pDirEnt);
    if (type == DT_DIR)
        return true;
    if (followLinks && type == DT_LNK) {
        // stat() follows the link to its target.
        lstring fname;
        fullName(fname);
        struct stat sb;
        return stat(fname.c_str(), &sb) == 0 && S_ISDIR(sb.st_mode);
    }
    return false;
}

//-------------------------------------------------------------------------------------------------
const char* Directory_files::name() const {
    return (my_pDirEnt != nullptr) ? my_pDirEnt->d_name : nullptr;
}

//-------------------------------------------------------------------------------------------------
bool Directory_files::is_link() const {
    return entryType(*this, my_pDirEnt) == DT_LNK;
}

//-------------------------------------------------------------------------------------------------
// Size isn't part of struct dirent - caller must stat()/lstat() the entry.
bool Directory_files::fileSize(uint64_t& /* outSize */) const {
    return false;
}

//-------------------------------------------------------------------------------------------------
const lstring& Directory_files::fullName(lstring& fname) const {
    if (my_pDirEnt == nullptr) {
        fname.clear();
        return fname;
    }
    return DirUtil::join(fname, my_baseDir, my_pDirEnt->d_name);
}
#endif

//-------------------------------------------------------------------------------------------------
// [static]
bool DirUtil::makeWriteableFile(const char* filePath, struct stat* info) {
    struct stat tmpStat;

    if (info == nullptr) {
        info = &tmpStat;
        if (stat(filePath, info) != 0)
            return false;
    }
#ifdef HAVE_WIN
    unsigned short mask = _S_IFREG + _S_IWRITE;
    return _chmod(filePath, info->st_mode | mask) == 0;
#else
    size_t mask = S_IFREG + S_IWRITE;
    return chmod(filePath, info->st_mode | mask) == 0;
#endif
}

//-------------------------------------------------------------------------------------------------
// [static] Extract directory part from path.
lstring& DirUtil::getDir(lstring& outDir, const lstring& inPath) {
    size_t nameStart = inPath.rfind(Directory_files::SLASH_CHAR);
    if (nameStart == string::npos)
        outDir.clear();
    else
        outDir = inPath.substr(0, nameStart);
    return outDir;
}

//-------------------------------------------------------------------------------------------------
// Extract name part from path.
lstring& DirUtil::getName(lstring& outName, const lstring& inPath) {
    size_t nameStart = inPath.rfind(Directory_files::SLASH_CHAR);
    if (nameStart == std::string::npos)
        outName = inPath;
    else
        outName = inPath.substr(nameStart + 1);
    return outName;
}

//-------------------------------------------------------------------------------------------------
// Extract name part from path.
lstring& DirUtil::removeExtn(lstring& outName, const lstring& inPath) {
    size_t extnPos = inPath.rfind(EXTN_CHAR);
    if (extnPos == std::string::npos)
        outName = inPath;
    else
        outName = inPath.substr(0, extnPos);
    return outName;
}

//-------------------------------------------------------------------------------------------------
// Extract name part from path.
lstring& DirUtil::getExt(lstring& outExt, const lstring& inPath) {
    size_t extPos = inPath.rfind(EXTN_CHAR);
    if (extPos == std::string::npos)
        outExt = "";
    else
        outExt = inPath.substr(extPos + 1);
    return outExt;
}

//-------------------------------------------------------------------------------------------------
// [static] Delete file
bool DirUtil::deleteFile(bool dryRun, const char* inPath) {
    if (dryRun) {
        std::cerr << "\nWould delete " << inPath << std::endl;
        return true;
    }

    int err = remove(inPath);
    if (err != 0) {
        err = errno;
        if (errno == EPERM || errno == EACCES) {
            setPermission(inPath, S_IWUSR);
        err = remove(inPath);
    }
    }

    if (err != 0)
        std::cerr << endl << strerror(errno) << " Failed deleting " << inPath << std::endl;
    else
        std::cerr << endl << "Deleted " << inPath << std::endl;


    return (err == 0);
}

/*
// ---------------------------------------------------------------------------
bool deleteFile(const char* path) {

#ifdef HAVE_WIN
    SetFileAttributes(path, FILE_ATTRIBUTE_NORMAL);
    if (0 == DeleteFile(path)) {
        DWORD err = GetLastError();
        if (err != ERROR_FILE_NOT_FOUND) {  // 2 = ERROR_FILE_NOT_FOUND
            std::cerr << err << " error trying to delete " << path << std::endl;
            return false;
        }
    }
#else
    unlink(path);
#endif
    return true;
}
*/

#ifdef HAVE_WIN

bool getFileInfo(const char* filePath, size_t& id, size_t& nLinks) {
    bool okay = false;
    LARGE_INTEGER fileId;
    fileId.QuadPart = 0;

    BY_HANDLE_FILE_INFORMATION ByHandleFileInformation;
    HANDLE fileHnd =
        CreateFile(filePath, FILE_READ_ATTRIBUTES, 7, 0, OPEN_EXISTING, FILE_FLAG_NO_BUFFERING, 0);
    if (fileHnd != INVALID_HANDLE_VALUE)
    {
        if (GetFileInformationByHandle(fileHnd, &ByHandleFileInformation))
        {
            nLinks = ByHandleFileInformation.nNumberOfLinks;
            fileId.LowPart = ByHandleFileInformation.nFileIndexLow;
            fileId.HighPart = ByHandleFileInformation.nFileIndexHigh;
            id = (size_t)fileId.QuadPart;
            okay = true;
        }
        ::CloseHandle(fileHnd);
    }
    return okay;
}

LinkStatus DirUtil::hardlink(bool dryRun, const char* masterPath, const char* linkPath) {
    LinkStatus status = dryRun ? DRYRUN : FAIL_LINK;

    size_t id1, id2;
    size_t links1, links2;
    bool statOk = getFileInfo(masterPath, id1, links1) && getFileInfo(linkPath, id2, links2);

    if (statOk && links1 > 0 && id1 == id2) {
        if (dryRun)
            std::cerr << "Linked already: << " << masterPath << " " << linkPath << std::endl;
        linkCnts.already++;
        return ALREADY;
    }

    if (!dryRun) {
        lstring tmpName = linkPath;
        tmpName += BACKUP_SUFFIX;
        if (::rename(linkPath, tmpName) == 0) {
            int statusCode = ! MoveFileEx(masterPath, linkPath, MOVEFILE_CREATE_HARDLINK);
            // int statusCode = ::link(masterPath, linkPath);
            if (statusCode == 0) {
                status = DirUtil::deleteFile(dryRun, tmpName) ? DONE : FAIL_DEL_BACKUP;
            } else {
                int error = errno;
                // std::cerr << "Link error: << " << strerror(error) << " on " << masterPath << " " << linkPath << std::endl;
                statusCode = ::rename(tmpName, linkPath);
                status = FAIL_LINK;
                errno = error;
            }
        } else {
            // int error = errno;
            // std::cerr << "Link rename error: << " << strerror(error) << " on " << masterPath << " " << linkPath << std::endl;
            status = FAIL_BACKUP;
        }

        if (status == DONE)
            linkCnts.completed++;
        else
            linkCnts.failed++;

    } else {
        std::cerr << "Would link " << masterPath << " and " << linkPath << std::endl;
    }
    return status;
}
#else
LinkStatus DirUtil::hardlink(bool dryRun, const char* masterPath, const char* linkPath) {
    LinkStatus status = dryRun ? DRYRUN : FAIL_LINK;
    
    struct stat infoMaster;
    struct stat infoLink;
    bool statOk = (stat(masterPath, &infoMaster) == 0) && (stat(linkPath, &infoLink) == 0);
            
    if (statOk && infoMaster.st_ino == infoLink.st_ino) {
        if (dryRun)
            std::cerr << "Linked already: << " << masterPath << " " << linkPath << std::endl;
        linkCnts.already++;
        return ALREADY;
    }
    
    if (!dryRun) {
        lstring tmpName = linkPath;
        tmpName += BACKUP_SUFFIX;
        if (::rename(linkPath, tmpName) == 0) {
            int statusCode = ::link(masterPath, linkPath);
            if (statusCode == 0) {
                if (infoMaster.st_mode != infoLink.st_mode)
                    std::cerr << "Link caused permissions to changed from="
                        << oct <<  infoLink.st_mode << " to " << oct << infoMaster.st_mode
                        << " " << linkPath
                        << std::endl;
                if (infoMaster.st_uid != infoLink.st_uid)
                    std::cerr << "Link caused user to change from="
                        <<  infoLink.st_uid << " to " << infoMaster.st_uid
                        << " " << linkPath
                        << std::endl;
                if (infoMaster.st_gid != infoLink.st_gid)
                    std::cerr << "Link caused group to change from="
                        <<  infoLink.st_uid << " to " << infoMaster.st_uid
                        << " " << linkPath
                        << std::endl;
                statusCode = ::unlink(tmpName);
                status = (statusCode == 0) ? DONE : FAIL_DEL_BACKUP;
            } else {
                int error = errno;
                // std::cerr << "Hardlink error: << " << strerror(error) << " on " << masterPath << " " << linkPath << std::endl;
                statusCode = ::rename(tmpName, linkPath);
                status = FAIL_LINK;
                errno = error;
            }
        } else {
            // int error = errno;
            // std::cerr << "Hardlink rename error: << " << strerror(error) << " on " << masterPath << " " << linkPath << std::endl;
            status = FAIL_BACKUP;
        }
        
        if (status == DONE)
            linkCnts.completed++;
        else
            linkCnts.failed++;
        
    } else {
        std::cerr << "Would link " << masterPath << " and " << linkPath << std::endl;
    }
    return status;
}
#endif

//-------------------------------------------------------------------------------------------------
// [static] Set permission on relative path file and directories.
bool DirUtil::setPermission(const char* relPath, unsigned permission, bool setAllParts) {
    if (relPath == nullptr || strlen(relPath) <= 1)
        return true;

    lstring dir;
    struct stat pathStat;
    int err = stat(relPath, &pathStat);
    if (err == 0) {
        if ((pathStat.st_mode & permission) != permission) {
            err = chmod(relPath, pathStat.st_mode | permission);
            // Windows
            // SetFileAttributes(filename, attributes | FILE_ATTRIBUTE_READONLY)
        }
        if (setAllParts)
            return setPermission(getDir(dir, relPath), permission, true);
    }
    return (err == 0);
}

// ---------------------------------------------------------------------------
size_t DirUtil::fileLength(const lstring& path) {
    struct stat info;
    return ( stat(path, &info) == 0 ) ? info.st_size : -1;
}

//-------------------------------------------------------------------------------------------------
bool DirUtil::fileExists(const char* path) {
#ifdef HAVE_WIN
    const DWORD attr = GetFileAttributes(path);
    return ( attr != INVALID_FILE_ATTRIBUTES );
#else
    return access(path, F_OK) == 0;
#endif
}

//-------------------------------------------------------------------------------------------------
bool DirUtil::isSameFile(const char* path1, const char* path2) {
#ifdef HAVE_WIN
    // st_ino from _stat()/_stat64() isn't reliably populated on Windows - use the
    // volume serial number + file index pair from GetFileInformationByHandle instead,
    // the standard way to get a stable per-file identity on NTFS.
    bool same = false;
    HANDLE h1 = CreateFile(path1, 0, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                            NULL, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, NULL);
    HANDLE h2 = CreateFile(path2, 0, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                            NULL, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, NULL);
    if (h1 != INVALID_HANDLE_VALUE && h2 != INVALID_HANDLE_VALUE) {
        BY_HANDLE_FILE_INFORMATION info1, info2;
        if (GetFileInformationByHandle(h1, &info1) && GetFileInformationByHandle(h2, &info2)) {
            same = info1.dwVolumeSerialNumber == info2.dwVolumeSerialNumber
                && info1.nFileIndexHigh == info2.nFileIndexHigh
                && info1.nFileIndexLow == info2.nFileIndexLow;
        }
    }
    if (h1 != INVALID_HANDLE_VALUE) CloseHandle(h1);
    if (h2 != INVALID_HANDLE_VALUE) CloseHandle(h2);
    return same;
#else
    struct stat stat1, stat2;
    return stat(path1, &stat1) == 0 && stat(path2, &stat2) == 0
        && stat1.st_dev == stat2.st_dev && stat1.st_ino == stat2.st_ino;
#endif
}

//-------------------------------------------------------------------------------------------------
void DirUtil::showLink(LinkStatus status, const char* masterPath, const char* linkPath) {
    int error = errno;
    switch (status) {
        case DRYRUN:
            std::cerr << "Would link:" << masterPath << " and " << linkPath << std::endl;
            break;
        case ALREADY:
            std::cerr << "Already linked:" << masterPath << " and " << linkPath << std::endl;
            break;
        case DONE:
            std::cerr << "Linked:" << masterPath << " and " << linkPath << std::endl;
            break;
        case FAIL_BACKUP:
            std::cerr << "Link backup failed:" << strerror(error) << " on " << linkPath << std::endl;
            break;
        case FAIL_LINK:
            std::cerr << "Link failed:" << strerror(error) << " on " << masterPath << " and " << linkPath << std::endl;
            break;
        case FAIL_RESTORE:
            std::cerr << "Link restore failed:" << strerror(error) << " on " << linkPath << "_tmp\n";
            break;
        case FAIL_DEL_BACKUP:
            std::cerr << "Link del backup failed: << " << strerror(error) << " on " << linkPath << "_tmp\n";
            break;
    }
}
