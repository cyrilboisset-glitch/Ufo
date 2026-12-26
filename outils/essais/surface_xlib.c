/* Couche Vulkan d'essai : offre VK_KHR_xlib_surface au-dessus de VK_KHR_xcb_surface, pour lancer
 * Godot avec SwiftShader, qui lit les textures ETC2 telles quelles, comme un téléphone.
 *   gcc -shared -fPIC -o libxlib.so outils/essais/surface_xlib.c -ldl
 * Puis une couche implicite (~/.local/share/vulkan/implicit_layer.d/*.json) qui pointe libxlib.so et
 * déclare l'extension d'instance VK_KHR_xlib_surface, et VK_DRIVER_FILES vers SwiftShader. */
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <dlfcn.h>
#include <vulkan/vulkan_core.h>
#include <vulkan/vk_layer.h>
typedef struct { VkStructureType sType; const void *pNext; VkFlags flags; void *dpy; unsigned long window; } XlibInfo;
typedef struct { VkStructureType sType; const void *pNext; VkFlags flags; void *connection; uint32_t window; } XcbInfo;
static PFN_vkGetInstanceProcAddr suivant;
static VkInstance inst;
static VkResult creer_xlib(VkInstance i, const XlibInfo *x, const VkAllocationCallbacks *a, VkSurfaceKHR *s) {
  void *(*conn)(void *) = (void *(*)(void *))dlsym(dlopen("libX11-xcb.so.1", RTLD_NOW), "XGetXCBConnection");
  XcbInfo c = { (VkStructureType)1000005000, NULL, 0, conn(x->dpy), (uint32_t)x->window };
  VkResult (*f)(VkInstance, const XcbInfo *, const VkAllocationCallbacks *, VkSurfaceKHR *) =
    (void *)suivant(i, "vkCreateXcbSurfaceKHR");
  return f(i, &c, a, s);
}
static VkResult creer_instance(const VkInstanceCreateInfo *ci, const VkAllocationCallbacks *a, VkInstance *out) {
  VkLayerInstanceCreateInfo *l = (void *)ci->pNext;
  while (l && !(l->sType == VK_STRUCTURE_TYPE_LOADER_INSTANCE_CREATE_INFO && l->function == VK_LAYER_LINK_INFO)) l = (void *)l->pNext;
  suivant = l->u.pLayerInfo->pfnNextGetInstanceProcAddr;
  l->u.pLayerInfo = l->u.pLayerInfo->pNext;
  VkInstanceCreateInfo c = *ci;
  const char **n = malloc(sizeof(char *) * ci->enabledExtensionCount);
  for (uint32_t k = 0; k < ci->enabledExtensionCount; k++)
    n[k] = strcmp(ci->ppEnabledExtensionNames[k], "VK_KHR_xlib_surface") ? ci->ppEnabledExtensionNames[k] : "VK_KHR_xcb_surface";
  c.ppEnabledExtensionNames = n;
  PFN_vkCreateInstance f = (PFN_vkCreateInstance)suivant(NULL, "vkCreateInstance");
  VkResult r = f(&c, a, out);
  inst = *out;
  free(n);
  return r;
}
static PFN_vkVoidFunction adresse(VkInstance i, const char *n) {
  if (!strcmp(n, "vkGetInstanceProcAddr")) return (PFN_vkVoidFunction)adresse;
  if (!strcmp(n, "vkCreateInstance")) return (PFN_vkVoidFunction)creer_instance;
  if (!strcmp(n, "vkCreateXlibSurfaceKHR")) return (PFN_vkVoidFunction)creer_xlib;
  return suivant ? suivant(i, n) : NULL;
}
VKAPI_ATTR VkResult VKAPI_CALL vkNegotiateLoaderLayerInterfaceVersion(VkNegotiateLayerInterface *v) {
  v->loaderLayerInterfaceVersion = 2;
  v->pfnGetInstanceProcAddr = adresse;
  v->pfnGetDeviceProcAddr = NULL;
  v->pfnGetPhysicalDeviceProcAddr = NULL;
  return VK_SUCCESS;
}
