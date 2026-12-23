package scaffolder

import (
	"maps"
	"slices"
)

func ProjectTypes() []string { return sortedKeys(buildersMap) }

func APIStyles() []string { return sortedKeys(apiRecipes) }

func Brokers() []string { return sortedKeys(workerRecipes) }

func Databases() []string {
	return slices.DeleteFunc(sortedKeys(databaseRecipes), func(d string) bool { return d == "memory" })
}

func IsRelational(database string) bool { return Project{Database: database}.IsRelational() }

func CIs() []string { return sortedKeys(ciRecipes) }

func sortedKeys[V any](m map[string]V) []string {
	return slices.Sorted(maps.Keys(m))
}
