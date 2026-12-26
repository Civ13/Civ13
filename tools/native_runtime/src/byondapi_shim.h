#ifndef CIV13_BYONDAPI_SHIM_H
#define CIV13_BYONDAPI_SHIM_H

#if defined(_WIN32) && !defined(WIN32)
#define WIN32
#endif

#ifdef CIV13_NATIVE_OFFLINE_TEST

#include <cstdint>

typedef unsigned char  u1c;
typedef signed   char  s1c;
typedef unsigned short u2c;
typedef signed   short s2c;
typedef unsigned long  u4c;
typedef signed   long  s4c;
typedef u1c ByondValueType;

#define u1cMASK ((u1c)0xff)
#define u2cMASK ((u2c)0xffff)
#define u4cMASK ((u4c)0xffffffffL)
#define NONE u2cMASK

#if defined(_WIN32) || defined(WIN32)
#define BYOND_EXPORT __declspec(dllexport)
#else
#define BYOND_EXPORT __attribute__((visibility("default")))
#endif

union ByondValueData {
	u4c ref;
	float num;
};

struct CByondValue {
	ByondValueType type;
	u1c junk1, junk2, junk3;
	ByondValueData data;
};

#ifdef __cplusplus
extern "C" {
#endif

void Byond_GetVersion(u4c *version, u4c *build);
u4c Byond_GetDMBVersion();
u4c Byond_GetStrId(char const *str);
bool Byond_ReadVarByStrId(CByondValue const *loc, u4c varname, CByondValue *result);
bool Byond_ReadList(CByondValue const *loc, CByondValue *list, u4c *len);
bool Byond_ReadListAssoc(CByondValue const *loc, CByondValue *list, u4c *len);
bool Byond_Refcount(CByondValue const *src, u4c *result);
bool Byond_TestRef(CByondValue *src);
bool Byond_ToString(CByondValue const *src, char *buf, u4c *buflen);

void ByondValue_Clear(CByondValue *v);
ByondValueType ByondValue_Type(CByondValue const *v);
bool ByondValue_IsNull(CByondValue const *v);
bool ByondValue_IsNum(CByondValue const *v);
bool ByondValue_IsStr(CByondValue const *v);
bool ByondValue_IsList(CByondValue const *v);
float ByondValue_GetNum(CByondValue const *v);
u4c ByondValue_GetRef(CByondValue const *v);
void ByondValue_SetNum(CByondValue *v, float f);
void ByondValue_SetStr(CByondValue *v, char const *str);
bool ByondValue_Equals(CByondValue const *a, CByondValue const *b);
void ByondValue_IncRef(CByondValue const *src);
void ByondValue_DecRef(CByondValue const *src);

#ifdef __cplusplus
}
#endif

#else
#include "byondapi.h"
#endif

#endif // CIV13_BYONDAPI_SHIM_H
